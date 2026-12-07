import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';
import 'package:my_expense_tracker/core/notifications/roman_notifications.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';
import 'package:my_expense_tracker/features/settings/presentation/notification_preferences.dart';

class CapturingNotifications extends NotificationService {
  final messages = <String>[];
  final titles = <String>[];
  final payloads = <String?>[];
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
    titles.add(title);
    payloads.add(payload);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  setUpAll(() => RomanNotifications.load());
  late LedgerStore store;
  late CapturingNotifications service;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    await store.updateSettings({'notifications': true});
    service = CapturingNotifications();
  });
  tearDown(() => store.dispose());
  testWidgets(
    'preview and repeated test notifications advance the funny dialogue',
    (tester) async {
      final google = GoogleService(store);
      addTearDown(google.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: LedgerScope(
            store: store,
            google: google,
            notifications: service,
            child: const NotificationPreferencesPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Send Test Notification'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send Test Notification'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send Test Notification'));
      await tester.pumpAndSettle();
      expect(service.messages.length, 2);
      expect(service.messages.first, isNot(service.messages.last));
      final history =
          (store.settings['budgetDialogueRecentIds'] as Map).values.single
              as List;
      expect(history.length, 2);
      await tester.tap(find.text('Preview Notification'));
      await tester.pumpAndSettle();
      expect(
        ((store.settings['budgetDialogueRecentIds'] as Map).values.single
                as List)
            .length,
        3,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test('55 overspending alerts use full funny pool with no decorations across service reload', () async {
    final at = DateTime(2026, 12, 7, 12);
    await store.updateSettings({
      'notificationLanguage': 'ta_latn',
      'notificationPersonality': 'Friendly',
      'monthlyBudgetAlerts': false,
      'notificationEmojis': true,
    });
    final bodies = <String>[];
    final pool = RomanNotifications.templates.where(
      (t) => t['language'] == 'ta_latn' && t['event'] == 'budget_dialogue',
    );
    for (var i = 0; i < 55; i++) {
      if (i == 25) {
        await store.reload();
        service = CapturingNotifications();
      }
      final entry = Entry(id: 'joke-$i', amount: 110001, date: at);
      await store.save(entry);
      await service.checkBudgets(store, expense: entry, at: at);
      final body = service.messages.last;
      expect(
        pool.map(
          (t) => RomanNotifications.messageBody(
            t['message'] as String,
            'expense_over_limit',
            store.settings,
          ),
        ),
        contains(body),
      );
      expect(service.titles.last, 'My Expense Tracker');
      expect(bodies.reversed.take(49), isNot(contains(body)));
      bodies.add(body);
    }
    expect(bodies.take(50).toSet().length, 50);
    expect(
      (store.settings['budgetDialogueRecentIds'] as Map)['ta_latn'],
      hasLength(49),
    );
  });
  test(
    'a zero adaptive allowance still warns for each newly confirmed expense',
    () async {
      final date = DateTime(2026, 12, 6, 12);
      await store.updateSettings({
        'adaptiveBudget': true,
        'monthlyBudgetAlerts': false,
      });
      final first = Entry(id: 'exhaust-budget', amount: 2000000, date: date);
      await store.save(first);
      await service.checkBudgets(store, at: date, expense: first);
      final second = Entry(id: 'over-zero', amount: 100, date: date);
      await store.save(second);
      await service.checkBudgets(store, at: date, expense: second);
      expect(service.messages.length, 2);
      await service.checkBudgets(store, at: date);
      expect(service.messages.length, 2);
    },
  );
  test(
    'budget notification taps open the dashboard including legacy alerts',
    () async {
      final date = DateTime(2026, 12, 6, 12);
      await store.save(Entry(amount: 75000, date: date));
      await service.checkBudgets(store, at: date);
      expect(service.payloads, ['home']);
      expect(notificationDestination(service.payloads.single), '/');
      expect(notificationDestination(null), '/');
      expect(notificationDestination('entry:sms:1'), '/approvals');
      expect(notificationDestination('reports'), '/reports');
      expect(notificationDestination('subscriptions'), '/subscriptions');
    },
  );
  test(
    'Android payment alerts use the expanded native category notification',
    () async {
      const channel = MethodChannel('selavu/device');
      MethodCall? shown;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            shown = call;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final actual = NotificationService()..ready = true;
      await store.ingest(
        Entry(id: 'synthetic', amount: 20000, merchant: 'SHOP', source: 'sms'),
      );
      await actual.show(
        store,
        77,
        'Payment detected',
        'SHOP: ₹200.00. Choose a category.',
        payload: 'entry:synthetic',
        approval: true,
      );
      expect(shown?.method, 'showCategoryNotification');
      expect(shown?.arguments['id'], 77);
      expect(shown?.arguments['payload'], 'entry:synthetic');
      expect(shown?.arguments['body'], contains('200.00'));
      expect(shown?.arguments['summary'], contains('200.00'));
    },
  );
  test('notification category actions add without opening a form and are idempotent', () async {
    for (final choice in notificationCategories.entries) {
      final id = 'inline-${choice.value}';
      await store.ingest(
        Entry(id: id, amount: 20000, merchant: id, source: 'sms'),
      );
      final added = await service.applyDetectionAction(
        store,
        'entry:$id',
        'add_category',
        choice.key,
      );
      expect(added!.status, 'confirmed');
      expect(added.category, choice.value);
      expect(
        added.type,
        choice.value == 'investments' ? 'investment' : 'expense',
      );
      expect(
        await service.applyDetectionAction(
          store,
          'entry:$id',
          'add_category',
          choice.key,
        ),
        isNull,
      );
    }
    expect(store.stats().monthlySpent, 80000);
    await store.ingest(
      Entry(id: 'inline-reject', amount: 10000, source: 'sms'),
    );
    await service.applyDetectionAction(
      store,
      'entry:inline-reject',
      'reject',
      null,
    );
    expect(store.entries.last.status, 'rejected');
    await store.ingest(
      Entry(id: 'invalid-choice', amount: 10000, source: 'sms'),
    );
    await expectLater(
      service.applyDetectionAction(
        store,
        'entry:invalid-choice',
        'add_category',
        'Unknown',
      ),
      throwsStateError,
    );
    expect(store.entries.last.status, 'pending');
  });
  test(
    'every new expense above the daily limit alerts without repeats on scans',
    () async {
      final date = DateTime(2026, 12, 6, 12);
      for (final (id, amount) in [
        ('first', 110000),
        ('second', 1000),
        ('third', 2000),
      ]) {
        final expense = Entry(id: id, amount: amount, date: date);
        await store.save(expense);
        final before = service.messages.length;
        await service.checkBudgets(store, at: date, expense: expense);
        expect(service.messages.length, before + 1);
        await service.checkBudgets(store, at: date);
        await service.checkBudgets(store, at: date, expense: expense);
        expect(service.messages.length, before + 1);
      }
      expect(store.list('expenseAlerts').length, 3);
      expect(service.messages.toSet().length, 3);
    },
  );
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
      expect(android.actions!.map((a) => a.title), [
        'Choose category & add',
        'Reject',
      ]);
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
      expect(service.messages.any((m) => m.contains('Innikki selavu:')), false);
      expect(store.list('alerts').length, 5);
      expect(service.messages.last, isNot(contains('Spent')));
      expect(service.messages.last, isNot(contains('Remaining')));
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
