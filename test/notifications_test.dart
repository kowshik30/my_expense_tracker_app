import 'package:flutter_test/flutter_test.dart';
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
  late LedgerStore store;
  late CapturingNotifications service;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    await store.updateSettings({'notifications': true});
    service = CapturingNotifications();
  });
  tearDown(() => store.dispose());
  test('thresholds are emitted once even after expense changes', () async {
    final date = DateTime(2026, 12, 6, 12);
    await store.save(Entry(amount: 90000, date: date));
    await service.checkBudgets(store, at: date);
    final count = service.messages.length;
    expect(count, 3);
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
      expect(service.messages.length, 5);
      final after = DateTime(2027, 1, 1, 12);
      await store.save(Entry(amount: 50000, date: after));
      await service.checkBudgets(store, at: after);
      expect(service.messages.length, 6);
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
    expect(service.messages.length, 3);
  });
}
