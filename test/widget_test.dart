import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

void main() {
  late LedgerStore store;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    await store.updateSettings({'onboarded': true});
  });
  tearDown(() => store.dispose());
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ledgerProvider.overrideWith((ref) async => store)],
        child: const MyExpenseTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'notification Home navigation resets a previously selected History tab',
    (tester) async {
      await launch(tester);
      for (final token in ['first-alert', 'second-alert']) {
        await tester.tap(find.text('History').last);
        await tester.pumpAndSettle();
        expect(
          find.byType(NavigationBar).evaluate().single.widget,
          isA<NavigationBar>(),
        );
        final context = tester.element(find.byType(NavigationBar));
        GoRouter.of(context).go('/?home=$token');
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
        expect(find.byKey(const ValueKey('today-donut')), findsOneWidget);
      }
    },
  );

  testWidgets(
    'primary navigation opens implemented transaction and budget screens',
    (tester) async {
      await launch(tester);
      expect(find.text('Home'), findsOneWidget);
      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      expect(find.text('Transaction List'), findsOneWidget);
      await tester.tap(find.text('Budgets').last);
      await tester.pumpAndSettle();
      expect(find.text('Monthly budget'), findsOneWidget);
    },
  );
  testWidgets('detected payment requires choosing a category before adding', (
    tester,
  ) async {
    await store.ingest(
      Entry(
        id: 'category-review',
        amount: 24575,
        merchant: 'TEST SHOP',
        source: 'sms',
      ),
    );
    await launch(tester);
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Pending approvals'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending approvals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.text('Choose category'), findsOneWidget);
    expect(find.text('245.75'), findsOneWidget);
    await tester.tap(find.text('Add transaction'));
    await tester.pumpAndSettle();
    expect(store.entries.single.status, 'pending');
    expect(find.text('Choose a category before adding'), findsOneWidget);
    await tester.tap(find.text(store.categories['tea']!).first);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Add transaction'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(store.entries.single.status, 'confirmed');
    expect(store.entries.single.category, 'tea');
  });
  testWidgets('manual entry persists and immediately updates the dashboard', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manual Entry'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '123.45');
    await tester.tap(find.text('Save Expense'));
    for (var i = 0; i < 30 && store.entries.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
    expect(store.entries.length, 1);
    expect(store.entries.single.amount, 12345);
    expect(find.text('₹123.45'), findsWidgets);
  });
  testWidgets('new users see onboarding and start an empty ledger', (
    tester,
  ) async {
    await store.updateSettings({'onboarded': false});
    await launch(tester);
    expect(find.text('Start with an empty private ledger'), findsOneWidget);
    await tester.tap(find.text('Start with an empty private ledger'));
    await tester.pumpAndSettle();
    expect(store.entries, isEmpty);
    expect(find.text('Home'), findsOneWidget);
  });
  testWidgets(
    'home contains only charts and quick add with four destinations',
    (tester) async {
      await launch(tester);
      expect(find.byKey(const ValueKey('today-donut')), findsOneWidget);
      expect(find.byKey(const ValueKey('monthly-bars')), findsOneWidget);
      expect(find.text('Add Expense'), findsOneWidget);
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.text('Daily financial advice'), findsNothing);
      expect(find.text('Savings goals'), findsNothing);
      expect(
        find.text('No expenses yet. Make your first entry below.'),
        findsOneWidget,
      );
    },
  );
  testWidgets('compact and wide layouts have no overflow', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [const Size(320, 700), const Size(1024, 768)]) {
      tester.view.physicalSize = size;
      await launch(tester);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
    'History donut totals confirmed monthly consumption and refreshes',
    (tester) async {
      final now = indiaNow();
      final date = DateTime(now.year, now.month, 1);
      await store.save(
        Entry(
          id: 'monthly-food',
          amount: 10000,
          category: 'food',
          merchant: 'Monthly meal',
          date: date,
        ),
      );
      await store.save(
        Entry(
          amount: 5000,
          category: 'tea',
          merchant: 'Monthly tea',
          date: date,
        ),
      );
      await store.save(
        Entry(
          amount: 2000,
          type: 'refund',
          category: 'food',
          linkedId: 'monthly-food',
          date: date,
        ),
      );
      for (final type in ['income', 'transfer', 'investment']) {
        await store.save(
          Entry(
            amount: 90000,
            type: type,
            category: 'food',
            merchant: 'Excluded $type',
            date: date,
          ),
        );
      }
      await store.save(Entry(amount: 90000, status: 'pending', date: date));
      await store.save(Entry(amount: 90000, deleted: true, date: date));
      await store.save(
        Entry(amount: 90000, date: DateTime(now.year, now.month - 1, 1)),
      );
      await launch(tester);
      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('history-monthly-total')))
            .data,
        '₹130.00',
      );
      await tester.runAsync(
        () => store.save(store.entries.first.copy()..amount = 20000),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('history-monthly-total')))
            .data,
        '₹230.00',
      );
      final foodLegend = find.descendant(
        of: find.byKey(const ValueKey('history-monthly-card')),
        matching: find.text('Food and Dining'),
      );
      await tester.ensureVisible(foodLegend);
      await tester.pumpAndSettle();
      await tester.tap(foodLegend);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('history-monthly-donut')), findsNothing);
      expect(find.text('Monthly meal'), findsOneWidget);
      expect(find.text('Monthly tea'), findsNothing);
      expect(find.text('Excluded income'), findsNothing);
      expect(find.text('Excluded transfer'), findsNothing);
      expect(find.text('Excluded investment'), findsNothing);
    },
  );
  testWidgets(
    'History monthly donut supports month selection and an empty state',
    (tester) async {
      await launch(tester);
      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      expect(find.text('No expenses recorded for this month.'), findsOneWidget);
      final now = indiaNow();
      final other = now.month == 1 ? 2 : 1;
      await tester.tap(find.byKey(const ValueKey('history-month-selector')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(DateFormat.MMM().format(DateTime(now.year, other))).last,
      );
      await tester.pumpAndSettle();
      expect(
        find.text(DateFormat('MMM yyyy').format(DateTime(now.year, other))),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('history-monthly-total')))
            .data,
        '₹0.00',
      );
    },
  );
}
