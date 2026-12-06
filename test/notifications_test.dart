import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';

class CapturingNotifications extends NotificationService {
  final messages = <String>[];
  bool allowed = true;
  @override
  Future<bool> permissionGranted() async => allowed;
  CapturingNotifications() {
    ready = true;
  }
  @override
  Future<void> show(
    LedgerStore store,
    int id,
    String title,
    String body, {
    String? payload,
    bool approval = false,
  }) async {
    messages.add(body);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  late LedgerStore store;
  late CapturingNotifications service;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    await store.updateSettings({'notifications': true});
    service = CapturingNotifications();
  });
  tearDown(() => store.dispose());
  test(
    'privacy hides lock-screen details without replacing useful alert text',
    () async {
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      MethodCall? shown;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'show') shown = call;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      await store.updateSettings({'hideSensitive': true});
      final actual = NotificationService()..ready = true;
      await actual.show(
        store,
        42,
        'New transaction to review',
        'SWIGGY: ₹350.50',
        approval: true,
      );
      expect(shown?.arguments['title'], 'New transaction to review');
      expect(shown?.arguments['body'], 'SWIGGY: ₹350.50');
      final android = actual.details(approval: true, hidden: true).android!;
      expect(android.visibility, NotificationVisibility.private);
      expect(android.actions!.map((a) => a.title), ['Approve', 'Discard']);
      expect(actual.details().android!.actions, isNull);
    },
  );
  test('manual entries and pasted detections stay quiet; automatic detections alert', () async {
    var detected = 0;
    store.onDetected = (_) async {
      detected++;
    };
    await store.save(Entry(amount: 10000, source: 'manual'));
    await store.ingest(Entry(amount: 20000, source: 'paste'));
    expect(detected, 0);
    await store.ingest(
      Entry(amount: 30000, source: 'sms', sourceId: 'new-sms'),
      notify: true,
    );
    expect(detected, 1);
  });
  test(
    'daily thresholds alert once at each crossing with varied Tanglish copy',
    () async {
      final date = DateTime(2026, 12, 6, 12);
      for (final amount in [50000, 75000, 100000, 100001]) {
        await store.save(Entry(id: 'daily', amount: amount, date: date));
        await service.checkBudgets(store, at: date);
        await service.checkBudgets(store, at: date);
      }
      expect(service.messages.length, 4);
      expect(service.messages.toSet().length, 4);
      expect(
        service.messages.every((m) => m.startsWith('Innikki selavu:')),
        true,
      );
      expect(store.list('alerts').length, 5);
      expect(service.messages.last, contains('₹1,000.01'));
    },
  );
  test('thresholds are emitted once even after expense changes', () async {
    final date = DateTime(2026, 12, 6, 12);
    await store.save(Entry(amount: 90000, date: date));
    await service.checkBudgets(store, at: date);
    final count = service.messages.length;
    expect(count, 1);
    await service.checkBudgets(store, at: date);
    expect(service.messages.length, count);
    await store.save(store.entries.single.copy()..amount = 50000);
    await service.checkBudgets(store, at: date);
    await store.save(store.entries.single.copy()..amount = 90000);
    await service.checkBudgets(store, at: date);
    expect(service.messages.length, count);
  });
  test(
    'daily counters reset across year boundary and above 100 is immediate',
    () async {
      final before = DateTime(2026, 12, 31, 22);
      await store.save(Entry(amount: 100001, date: before));
      await service.checkBudgets(store, at: before);
      expect(service.messages.length, 1);
      final after = DateTime(2027, 1, 1, 12);
      await store.save(Entry(amount: 50000, date: after));
      await service.checkBudgets(store, at: after);
      expect(service.messages.length, 2);
    },
  );
  test(
    'disabled or silent notifications do not consume delivery markers',
    () async {
      final date = DateTime(2026, 12, 6, 12);
      await store.save(Entry(amount: 90000, date: date));
      await store.updateSettings({'notifications': false});
      await service.checkBudgets(store, at: date);
      expect(service.messages, isEmpty);
      expect(store.list('alerts'), isEmpty);
    },
  );
  test('OS-blocked notifications do not consume threshold markers', () async {
    final date = DateTime(2026, 12, 6, 12);
    await store.save(Entry(amount: 90000, date: date));
    service.allowed = false;
    await service.checkBudgets(store, at: date);
    expect(service.messages, isEmpty);
    expect(store.list('alerts'), isEmpty);
    service.allowed = true;
    await service.checkBudgets(store, at: date);
    expect(service.messages.length, 1);
  });
}
