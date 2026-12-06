import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/preview_data.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/finance_tools.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';
import 'package:my_expense_tracker/features/planning/presentation/planning_extensions.dart';
import 'package:my_expense_tracker/features/receipts/presentation/receipt_scanner.dart';

import 'receipt_fixture.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('additional features on an isolated Android demo ledger', (
    tester,
  ) async {
    final store = LedgerStore(AppDatabase.inMemory(), DemoCipher(), demo: true);
    await store.open();
    await seedFeaturePreview(store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ledgerProvider.overrideWith((ref) async => store)],
        child: const MyExpenseTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await binding.takeScreenshot(name);
    }

    Future<void> open(Widget page) async {
      unawaited(openPage(tester.element(find.byType(NavigationBar)), page));
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    Future<void> waitFor(bool Function() ready) async {
      for (var i = 0; i < 100 && !ready(); i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
      expect(ready(), true);
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const ValueKey('today-donut')), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-bars')), findsOneWidget);
    await shot('01-home');
    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    expect(find.text('Manual Entry'), findsOneWidget);
    expect(find.text('Scan Receipt'), findsOneWidget);
    expect(find.text('Paste Transaction Message'), findsOneWidget);
    await shot('02-add-expense-menu');
    await tester.tap(find.text('Manual Entry'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-amount')), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await open(const SmartBudgetPage());
    expect(find.text('Configured daily limit'), findsOneWidget);
    expect(find.text('Recommended daily limit'), findsOneWidget);
    await shot('03-smart-daily-budget');
    await back();
    final before = store.entries.length;
    await open(
      const AffordabilityPage(
        initialPurchase: {
          'name': 'Walking shoes',
          'amount': 180000,
          'category': 'shopping',
          'essential': false,
        },
      ),
    );
    expect(find.text('Before → After'), findsOneWidget);
    expect(store.entries.length, before);
    await shot('04-affordability');
    await back();
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar View'));
    await tester.pumpAndSettle();
    expect(find.text('Calendar View'), findsOneWidget);
    await shot('05-expense-calendar');
    await tester.tap(find.text('Transaction List'));
    await tester.pumpAndSettle();
    await open(ReceiptScannerPage(initialImage: receiptFixture()));
    await shot('06-receipt-scanner');
    await tester.ensureVisible(find.text('Extract receipt details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extract receipt details'));
    await waitFor(() => find.text('Review Receipt').evaluate().isNotEmpty);
    expect(find.text('1050.00'), findsOneWidget);
    expect(find.text('50.00'), findsOneWidget);
    expect(store.entries.length, before);
    await shot('07-receipt-approval');
    await tester.tap(find.text('Confirm Expense'));
    await waitFor(() => store.entries.any((e) => e.source == 'receipt'));
    await waitFor(
      () =>
          find.byType(NavigationBar).evaluate().isNotEmpty &&
          find.text('Review Receipt').evaluate().isEmpty,
    );
    expect(
      store.entries.where((e) => e.source == 'receipt').single.amount,
      105000,
    );
    expect(
      store.entries.where((e) => e.source == 'receipt').single.taxAmount,
      5000,
    );
    await open(const ExtendedRecurringPage());
    expect(find.text('Monthly recurring cost'), findsOneWidget);
    await shot('08-subscriptions-emi');
    await back();
    await open(const SplitExpensesPage());
    expect(find.text('Others owe me'), findsOneWidget);
    expect(FinanceActions(store).balances['demo-arun'], 20000);
    await shot('09-split-expenses');
    await back();
    await open(const WishlistPage());
    expect(find.text('Avoided spending'), findsOneWidget);
    await shot('10-wishlist-cooldown');
    await back();
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await store.updateSettings({'theme': 'Dark'});
    await tester.pumpAndSettle();
    await shot('11-dark-mode');
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.byKey(const ValueKey('today-donut')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    store.dispose();
  });
}
