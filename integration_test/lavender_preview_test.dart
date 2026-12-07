import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';
import 'package:my_expense_tracker/features/dashboard/presentation/analytics_page.dart';
import 'package:my_expense_tracker/features/settings/presentation/notification_preferences.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('lavender screens and analytics sections on Android', (
    tester,
  ) async {
    final store = LedgerStore(AppDatabase.inMemory(), DemoCipher(), demo: true);
    await store.open();
    await store.updateSettings({
      'onboarded': true,
      'theme': 'Light',
      'notifications': false,
      'notificationEmojis': true,
    });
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

    await shot('01-lavender-home');
    for (final tab in ['History', 'Budgets', 'Settings']) {
      await tester.tap(find.text(tab).last);
      await shot('02-${tab.toLowerCase()}');
    }
    await tester.tap(find.text('Home').last);
    await open(const AdvancedAnalyticsPage(analytics: true));
    await shot('03-analytics-overview');
    final vertical = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .last;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('analytics-daily-donut')),
      250,
      scrollable: vertical,
    );
    await tester.ensureVisible(
      find
          .ancestor(
            of: find.byKey(const ValueKey('analytics-daily-donut')),
            matching: find.byType(Card),
          )
          .first,
    );
    await shot('04-analytics-daily');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('analytics-monthly-donut')),
      250,
      scrollable: vertical,
    );
    await tester.ensureVisible(
      find
          .ancestor(
            of: find.byKey(const ValueKey('analytics-monthly-donut')),
            matching: find.byType(Card),
          )
          .first,
    );
    await shot('05-analytics-monthly');
    await tester.scrollUntilVisible(
      find.text('Spending calendar'),
      250,
      scrollable: vertical,
    );
    await shot('06-analytics-calendar');
    await tester.scrollUntilVisible(
      find.text('More details'),
      250,
      scrollable: vertical,
    );
    await tester.tap(find.text('More details'));
    await shot('07-analytics-details');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await open(const NotificationPreferencesPage());
    await shot('08-notification-preview');
    await tester.pageBack();
    await store.updateSettings({'theme': 'Dark'});
    await shot('09-dark-home');
    await open(const AdvancedAnalyticsPage(analytics: true));
    await shot('10-dark-analytics');
    await tester.pumpWidget(const SizedBox.shrink());
    store.dispose();
  });
}
