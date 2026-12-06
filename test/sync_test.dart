import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';

class FakeGoogle extends GoogleService {
  FakeGoogle(super.store);
  final remote = <List<Object?>>[];
  bool failAfterWrite = false, offline = false;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String url, {
    Object? body,
    bool background = false,
  }) async {
    if (offline) throw StateError('Offline');
    if (method == 'GET') {
      return {'values': url.contains('Transactions!') ? remote : []};
    }
    if (url.endsWith('/values:batchUpdate')) {
      var wroteTransaction = false;
      for (final data in (body as Map)['data'] as List) {
        final range = data['range'] as String;
        if (!range.startsWith('Transactions!')) continue;
        final number =
            int.parse(RegExp(r'A(\d+)').firstMatch(range)!.group(1)!) - 2;
        while (remote.length <= number) {
          remote.add([]);
        }
        remote[number] = List<Object?>.from(data['values'][0] as List);
        wroteTransaction = true;
      }
      if (failAfterWrite && wroteTransaction) {
        failAfterWrite = false;
        throw StateError('Response lost after server commit');
      }
    }
    return {};
  }
}

void main() {
  late LedgerStore store;
  late FakeGoogle google;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    await store.updateSettings({'spreadsheetId': 'synthetic-sheet'});
    google = FakeGoogle(store);
  });
  tearDown(() {
    google.dispose();
    store.dispose();
  });
  test('receipt tax details sync while the private image remains excluded', () {
    final entry = Entry(
      id: 'tax-receipt',
      amount: 105000,
      taxAmount: 5000,
      receipt: 'private-image-id',
    );
    final row = google.row(entry);
    expect(jsonEncode(row), isNot(contains('private-image-id')));
    expect(google.fromRow(row).taxAmount, 5000);
  });
  test(
    'sync retry after lost acknowledgement does not duplicate rows',
    () async {
      await store.save(Entry(id: 'one', amount: 12345));
      google.failAfterWrite = true;
      await expectLater(google.sync(), throwsStateError);
      expect(store.list('queue'), isNotEmpty);
      await google.sync();
      expect(google.remote.length, 1);
      expect(store.list('queue'), isEmpty);
    },
  );
  test('offline edit survives retry and deletion syncs by stable ID', () async {
    final e = Entry(id: 'one', amount: 12345);
    await store.save(e);
    google.offline = true;
    await expectLater(google.sync(), throwsStateError);
    expect(store.entries.single.amount, 12345);
    google.offline = false;
    await google.sync();
    await store.deleteEntry(store.entries.single);
    await google.sync();
    expect(google.remote.length, 1);
    expect(google.remote.single[16], 'deleted');
  });
  test(
    'external change and local edit produce conflict rather than overwrite',
    () async {
      await store.save(Entry(id: 'one', amount: 10000));
      await google.sync();
      google.remote.single[3] = '200.00';
      await store.save(store.entries.single.copy()..amount = 30000);
      await google.sync();
      expect(store.list('conflicts').length, 1);
      expect(google.remote.single[3], '200.00');
      await google.resolve('one', useRemote: true);
      expect(store.entries.single.amount, 20000);
    },
  );
  test(
    'restoration imports remote confirmed records and linked refunds',
    () async {
      final e = Entry(
        id: 'remote',
        amount: 10001,
        type: 'refund',
        linkedId: 'original',
      );
      google.remote.add(google.row(e));
      await google.sync(restore: true);
      expect(store.entries.single.id, 'remote');
      expect(store.entries.single.linkedId, 'original');
    },
  );
  test('sheets refuses duplicate transaction IDs', () async {
    final e = Entry(id: 'same', amount: 10000);
    google.remote.addAll([google.row(e), google.row(e)]);
    await expectLater(google.sync(), throwsStateError);
    expect(store.settings['syncError'], contains('Duplicate'));
  });
  test('Sheets never serializes receipt content or raw messages', () {
    final e = Entry(amount: 10000, receipt: 'local-receipt');
    final json = jsonEncode(google.row(e));
    expect(json, isNot(contains('local-receipt')));
    expect(json, isNot(contains('rawBody')));
  });
}
