import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';
import 'package:my_expense_tracker/features/dashboard/presentation/analytics_page.dart';
import 'package:my_expense_tracker/features/settings/presentation/appearance_section.dart';
import 'package:my_expense_tracker/features/expenses/presentation/entry_form.dart';
import 'package:my_expense_tracker/features/reports/presentation/final_reports.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Emerald themes switch instantly and cover existing app layouts',
    (tester) async {
      final store = LedgerStore(
        AppDatabase.inMemory(),
        DemoCipher(),
        demo: true,
      );
      await store.open();
      await store.updateSettings({'onboarded': true, 'notifications': false});
      await store.save(
        Entry(
          id: 'preview-income',
          amount: 5000000,
          type: 'income',
          category: 'salary',
          merchant: 'Demo salary',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [ledgerProvider.overrideWith((ref) async => store)],
          child: const MyExpenseTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();
      await binding.convertFlutterSurfaceToImage();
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

      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.light,
      );
      await shot('01-modern-home');
      for (final tab in ['History', 'Budgets']) {
        await tester.tap(find.text(tab).last);
        await shot('02-modern-${tab.toLowerCase()}');
      }
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      final scroll = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      await tester.scrollUntilVisible(
        find.byType(AppearanceSection),
        250,
        scrollable: scroll,
      );
      await tester.ensureVisible(find.byType(AppearanceSection));
      await shot('03-modern-appearance');
      await tester.tap(find.byKey(const ValueKey('appearance-Dark')));
      await shot('04-midnight-appearance');
      expect(store.settings['theme'], 'Dark');
      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('Home').last);
      await shot('05-midnight-home');
      await open(const AdvancedAnalyticsPage(analytics: true));
      await shot('06-midnight-analytics');
      await back();
      await open(const EntryForm());
      await shot('07-midnight-form');
      // Date picker exercises a themed dialog without changing financial data.
      final picker = showDatePicker(
        context: tester.element(find.byType(EntryForm)),
        initialDate: indiaNow(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      await tester.pump(const Duration(seconds: 1));
      await shot('08-midnight-dialog');
      Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
      await picker;
      await tester.pumpAndSettle();
      await back();
      await open(const FinancialActivityPage());
      await shot('09-midnight-income');
      await back();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(AppearanceSection));
      await tester.tap(find.byKey(const ValueKey('appearance-Light')));
      await shot('10-modern-restored');
      expect(store.settings['theme'], 'Light');
      await tester.tap(find.text('Home').last);
      await open(const AdvancedAnalyticsPage(analytics: true));
      await shot('11-modern-analytics');
      await back();
      await open(const EntryForm());
      await shot('12-modern-form');
      await back();
      await tester.pumpWidget(const SizedBox.shrink());
      store.dispose();
    },
  );
}
