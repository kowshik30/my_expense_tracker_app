import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/utils/money.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('redesign preview and expense lifecycle on an actual emulator', (
    tester,
  ) async {
    // Every record lives in this in-memory demo database; no real user storage is opened.
    final store = LedgerStore(AppDatabase.inMemory(), DemoCipher(), demo: true);
    await store.open();
    for (final e in store.entries.toList()) {
      await store.deleteEntry(e);
    }
    final now = indiaNow();
    for (var d = 1; d < now.day; d++) {
      await store.save(
        Entry(
          id: 'preview-month-$d',
          amount: [25000, 44000, 18500, 68000, 32000][d % 5],
          category: d.isEven ? 'groceries' : 'food',
          merchant: d.isEven ? 'Fresh Market' : 'Lunch & Co.',
          date: DateTime(now.year, now.month, d, 12),
          source: 'demo',
        ),
      );
    }
    for (final row in [
      ('food', 'Lunch & Co.', 35000),
      ('transport', 'City ride', 18000),
      ('tea', 'Coffee break', 8000),
    ]) {
      await store.save(
        Entry(
          id: 'preview-${row.$1}',
          amount: row.$3,
          category: row.$1,
          merchant: row.$2,
          date: DateTime(now.year, now.month, now.day, 9),
          source: 'demo',
        ),
      );
    }
    await store.ingest(
      Entry(
        id: 'preview-approve',
        amount: 12500,
        category: 'groceries',
        merchant: 'Demo approval',
        source: 'sms',
        sourceId: 'preview-approve',
      ),
    );
    await store.ingest(
      Entry(
        id: 'preview-reject',
        amount: 9900,
        category: 'food',
        merchant: 'Demo rejection',
        source: 'email',
        sourceId: 'preview-reject',
      ),
    );
    await store.updateSettings({
      'onboarded': true,
      'theme': 'Light',
      'notifications': false,
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ledgerProvider.overrideWith((ref) async => store)],
        child: const MyExpenseTrackerApp(),
      ),
    );
    await tester.pumpAndSettle();
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await binding.takeScreenshot(name);
    }

    await capture('01-home');
    await tester.tap(find.text('Food and Dining').first);
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    expect(find.text('City ride'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final bars = tester.getRect(find.byKey(const ValueKey('monthly-bars')));
    await tester.tapAt(Offset(bars.left + 3, bars.bottom - 35));
    await tester.pumpAndSettle();
    if (now.day > 1) expect(find.text('₹440.00'), findsWidgets);
    final monthLabel = DateFormat('MMM yyyy').format(now);
    await tester.tap(find.text(monthLabel));
    await tester.pumpAndSettle();
    final otherMonth = now.month == 1 ? 2 : 1;
    await tester.tap(
      find.text(DateFormat.MMM().format(DateTime(now.year, otherMonth))).last,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('month-total'))).data,
      '₹0.00',
    );
    await tester.tap(
      find.text(DateFormat('MMM yyyy').format(DateTime(now.year, otherMonth))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(DateFormat.MMM().format(now)).last);
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey('monthly-bars')),
      const Offset(0, -160),
    );
    await tester.pumpAndSettle();
    await capture('01b-home-month');
    await tester.tap(find.byKey(const ValueKey('add-expense')));
    await tester.pumpAndSettle();
    await capture('02-add-expense');
    await tester.enterText(
      find.byKey(const ValueKey('quick-amount')),
      '123.45',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-merchant')),
      'Preview saved expense',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-save')));
    await tester.pumpAndSettle();
    expect(
      store.entries
          .where((e) => e.merchant == 'Preview saved expense')
          .single
          .amount,
      12345,
    );
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await capture('03-history');
    expect(find.byKey(const ValueKey('history-monthly-donut')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('history-monthly-total')))
          .data,
      Money.formatPaise(
        store.entries.fold<int>(
          0,
          (sum, e) =>
              sum + (e.consumption && sameMonth(e.date, now) ? e.spending : 0),
        ),
      ),
    );
    // Edit through the actual history and full detail workflow.
    await tester.scrollUntilVisible(
      find.text('Preview saved expense'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Preview saved expense'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Edit'),
      350,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '140.00');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(
      store.entries
          .where((e) => e.merchant == 'Preview saved expense')
          .single
          .amount,
      14000,
    );
    await tester.scrollUntilVisible(
      find.text('Delete transaction'),
      350,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(
      store.entries
          .where((e) => e.merchant == 'Preview saved expense')
          .single
          .deleted,
      isTrue,
    );
    await tester.scrollUntilVisible(
      find.text('Pending approvals'),
      -300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Pending approvals').first);
    await tester.pumpAndSettle();
    await capture('06-approvals');
    await tester.tap(find.text('Log Expense').first);
    await tester.pumpAndSettle();
    expect(
      store.entries.where((e) => e.id == 'preview-approve').single.status,
      'confirmed',
    );
    await tester.tap(find.text('Reject').first);
    await tester.pumpAndSettle();
    expect(
      store.entries.where((e) => e.id == 'preview-reject').single.status,
      'rejected',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budgets').last);
    await tester.pumpAndSettle();
    await capture('04-budgets');
    // Edit a real budget through its dialog.
    await tester.tap(find.byTooltip('Edit Monthly budget'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '22000');
    await tester.tap(find.text('Save').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(store.budgets.monthly, 2200000);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    // Change the actual persisted theme preference, then verify the same app in dark mode.
    await store.updateSettings({'theme': 'Dark'});
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await capture('05-dark-mode');
    await store.updateSettings({'theme': 'Light'});
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
