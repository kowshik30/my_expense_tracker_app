import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/sms_service.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LedgerStore store;
  final calls = <MethodCall>[];
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SmsService.channel, (call) async {
          calls.add(call);
          if (call.method == 'smsSupported') return true;
          if (call.method == 'requestSms') return false;
          if (call.method == 'readSms') {
            return [
              {
                'id': 'synthetic-1',
                'sender': 'HDFC',
                'body': 'INR 350.50 debited at SWIGGY UPI Ref: SYN123456',
                'date': DateTime.now().millisecondsSinceEpoch,
              },
            ];
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SmsService.channel, null);
    store.dispose();
  });
  test(
    'SMS permission denial never enables detection or background tasks',
    () async {
      await expectLater(SmsService.enable(store), throwsStateError);
      expect(store.settings['smsEnabled'], isNot(true));
      expect(calls.map((c) => c.method), ['smsSupported', 'requestSms']);
    },
  );
  test(
    'automatic scans only run after user opt-in and use a scan watermark',
    () async {
      expect(await SmsService.scan(store, automatic: true), 0);
      expect(calls, isEmpty);
      await store.updateSettings({'smsEnabled': true});
      var notifications = 0;
      store.onDetected = (_) async {
        notifications++;
      };
      expect(await SmsService.scan(store, automatic: true), 1);
      expect(store.entries.single.id, 'sms:synthetic-1');
      expect(store.entries.single.status, 'pending');
      expect(store.stats().monthlySpent, 0);
      expect((calls.last.arguments as Map)['since'], isA<int>());
      expect(store.settings['lastAutomaticSmsScanMs'], isA<int>());
      expect(notifications, 1);
      await store.reject(store.entries.single);
      await SmsService.scan(store, automatic: true);
      expect(store.entries.length, 1);
      expect(store.entries.single.status, 'rejected');
      expect(notifications, 1);
    },
  );
  test('historical imports stay silent and do not persist raw SMS', () async {
    var notifications = 0;
    store.onDetected = (_) async {
      notifications++;
    };
    await SmsService.scan(store, days: 30);
    expect(notifications, 0);
    expect((calls.single.arguments as Map)['days'], 30);
    expect(store.entries.single.amount, 35050);
    expect(store.entries.single.reference, 'SYN123456');
    expect(store.exportJson(), isNot(contains('INR 350.50 debited')));
  });
}
