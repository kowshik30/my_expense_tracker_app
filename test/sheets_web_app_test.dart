import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/core/services/sheets_web_app.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

const endpoint = 'https://script.google.com/macros/s/test-deployment/exec';
final key = 'synthetic-test-key-'.padRight(64, 'x');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('template schema matches app sheet names and headers', () async {
    final schema = jsonDecode(
      await File('tools/sheets_connector/schema.json').readAsString(),
    ) as Map;
    expect(schema.keys.toSet(), GoogleService.tabs.toSet());
    expect(schema['Transactions'], GoogleService.transactionHeaders);
  });

  test('rejects insecure URLs and undeployed editor links', () {
    for (final url in [
      'http://script.google.com/macros/s/x/exec',
      'https://example.com/macros/s/x/exec',
      'https://script.google.com/macros/s/x/dev',
      '$endpoint?key=secret',
      'https://script.google.com.evil.test/macros/s/x/exec',
    ]) {
      expect(() => SheetsWebApp.endpoint(url), throwsFormatException);
    }
    expect(SheetsWebApp.endpoint(endpoint).toString(), endpoint);
  });

  test(
    'follows ContentService redirect using GET without private key',
    () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) {
          expect(request.method, 'POST');
          expect(jsonDecode(request.body)['key'], key);
          return http.Response(
            '',
            302,
            headers: {
              'location': 'https://script.googleusercontent.com/macros/echo?result=one-time',
            },
          );
        }
        expect(request.method, 'GET');
        expect(request.body, isEmpty);
        expect(request.headers.containsKey('authorization'), isFalse);
        expect(request.url.toString(), isNot(contains(key)));
        return http.Response('{"ok":true,"data":{"protocol":1}}', 200);
      });
      expect(
        await SheetsWebApp.call(client, endpoint, key, {'operation': 'info'}),
        {'protocol': 1},
      );
      expect(calls, 2);
      client.close();
    },
  );

  test('rejects login redirect and invalid key with specific errors', () async {
    final client = MockClient(
      (_) async => http.Response(
        '',
        302,
        headers: {'location': 'https://accounts.google.com/signin'},
      ),
    );
    await expectLater(
      SheetsWebApp.call(client, endpoint, key, {}),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('Anyone'),
        ),
      ),
    );
    client.close();
    final denied = MockClient(
      (_) async => http.Response('{"ok":false,"code":"unauthorized"}', 200),
    );
    await expectLater(
      SheetsWebApp.call(denied, endpoint, key, {}),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('sync key is incorrect'),
        ),
      ),
    );
    denied.close();
  });

  test(
    'connects, syncs and restores through web app without Google OAuth',
    () async {
      final tables = <String, List<List<Object?>>>{
        for (final name in GoogleService.tabs) name: [],
      };
      var reject = false;
      final contractRequests = <Map>[];
      final client = MockClient((request) async {
        expect(request.url.host, 'script.google.com');
        final input = jsonDecode(request.body) as Map;
        contractRequests.add(input);
        expect(input['key'], key);
        if (reject) throw const SocketException('offline');
        Map<String, dynamic> data = {};
        if (input['operation'] == 'info') {
          data = {'spreadsheetId': 'synthetic-sheet-id', 'protocol': 1};
        } else {
          expect(input['spreadsheetId'], 'synthetic-sheet-id');
          final resource = input['resource'] as String;
          if (resource.isEmpty) {
            data = {
              'sheets': [
                for (final name in tables.keys)
                  {
                    'properties': {'title': name},
                  },
              ],
            };
          } else if (input['method'] == 'GET') {
            final name = resource
                .substring(8)
                .split('!')
                .first
                .replaceAll("'", '');
            data = {'values': tables[name] ?? []};
          } else if (resource == '/values:batchUpdate') {
            for (final item in input['body']['data'] as List) {
              final range = item['range'] as String;
              final name = range.split('!').first.replaceAll("'", '');
              final row = int.parse(RegExp(r'A(\d+)').firstMatch(range)![1]!);
              if (row == 1) continue;
              final target = tables[name]!;
              final values = item['values'] as List;
              for (var i = 0; i < values.length; i++) {
                while (target.length < row - 1 + i) {
                  target.add([]);
                }
                target[row - 2 + i] = List<Object?>.from(values[i] as List);
              }
            }
          }
        }
        return http.Response(jsonEncode({'ok': true, 'data': data}), 200);
      });
      final store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await store.open();
      final google = GoogleService(store, client: client);
      await google.connectWebApp(endpoint, key);
      expect(google.sheetsConnected, isTrue);
      expect(store.settings['googleConnected'], isNot(true));
      expect(jsonEncode(store.documents), isNot(contains(key)));
      await store.save(
        Entry(id: 'web-expense', amount: 12500, merchant: 'Test shop'),
      );
      reject = true;
      await expectLater(google.sync(), throwsA(isA<SocketException>()));
      expect(store.list('queue'), isNotEmpty);
      reject = false;
      await google.sync();
      await google.sync();
      expect(
        tables['Transactions']!
            .where((r) => r.isNotEmpty && r[0] == 'web-expense')
            .length,
        1,
      );
      final second = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await second.open();
      final restored = GoogleService(second, client: client);
      await restored.connectWebApp(endpoint, key);
      await restored.sync(restore: true);
      expect(
        second.entries.singleWhere((e) => e.id == 'web-expense').amount,
        12500,
      );
      await google.disconnectWebApp();
      final contractPath = Platform.environment['SHEETS_CONTRACT_REQUESTS'];
      if (contractPath != null) {
        await File(contractPath).writeAsString(jsonEncode(contractRequests));
      }
      expect(google.sheetsConnected, isFalse);
      expect(
        await GoogleService.secure.read(key: 'sheets_web_app_key'),
        isNull,
      );
      google.dispose();
      store.dispose();
      second.dispose();
    },
  );
}
