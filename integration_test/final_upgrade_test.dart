import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/notifications/roman_notifications.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';
import 'package:my_expense_tracker/features/planning/presentation/financial_pages.dart';
import 'package:my_expense_tracker/features/reports/presentation/final_reports.dart';
import 'package:my_expense_tracker/features/settings/presentation/notification_preferences.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('final upgrade screens and measured synthetic ledger sizes', (
    tester,
  ) async {
    final measurements = <Map<String, Object?>>[];
    await RomanNotifications.load();
    for (final count in [1000, 10000, 50000]) {
      final db = AppDatabase.inMemory();
      await db.customStatement(
        'CREATE TABLE IF NOT EXISTS records (kind TEXT NOT NULL,id TEXT NOT NULL,payload TEXT NOT NULL,PRIMARY KEY(kind,id))',
      );
      final now = indiaNow();
      await db.batch((batch) {
        batch.customStatement(
          'INSERT INTO records(kind,id,payload) VALUES(?,?,?)',
          [
            'settings',
            'main',
            jsonEncode({
              'onboarded': true,
              'permissionsSetupVersion': 2,
              'legacyMigrated': true,
              'featuresVersion': 1,
              'finalUpgradeVersion': 1,
              'notifications': false,
              'theme': 'Light',
            }),
          ],
        );
        for (var i = 0; i < count; i++) {
          final e = Entry(
            id: 'benchmark-$i',
            amount: 100 + (i % 200) * 100,
            category: ['food', 'tea', 'groceries', 'transport'][i % 4],
            merchant: 'Synthetic merchant ${i % 30}',
            date: DateTime(now.year, now.month, now.day - i % 90, 8),
          );
          batch.customStatement(
            'INSERT INTO records(kind,id,payload) VALUES(?,?,?)',
            ['entries', e.id, jsonEncode(e.toJson())],
          );
        }
      });
      final store = LedgerStore(db, DemoCipher(), demo: true);
      final load = Stopwatch()..start();
      await store.open();
      load.stop();
      final calculation = Stopwatch()..start();
      final stats = store.stats();
      final monthly = stats.monthlySpent;
      final categories = stats.categories(stats.month);
      calculation.stop();
      expect(monthly, greaterThan(0));
      expect(categories.length, 4);
      final timings = <FrameTiming>[];
      void capture(List<FrameTiming> frames) => timings.addAll(frames);
      SchedulerBinding.instance.addTimingsCallback(capture);
      final firstFrame = Stopwatch()..start();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [ledgerProvider.overrideWith((ref) async => store)],
          child: const MyExpenseTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();
      firstFrame.stop();
      expect(find.byKey(const ValueKey('today-donut')), findsOneWidget);
      expect(find.byKey(const ValueKey('monthly-bars')), findsOneWidget);
      final history = Stopwatch()..start();
      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      history.stop();
      final scroll = Stopwatch()..start();
      final verticalScroll = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      final scrollState = tester.state<ScrollableState>(verticalScroll);
      final beforeScroll = scrollState.position.pixels;
      await tester.fling(verticalScroll, const Offset(0, -500), 1200);
      await tester.pumpAndSettle();
      scroll.stop();
      expect(scrollState.position.pixels, greaterThan(beforeScroll));
      expect(tester.takeException(), isNull);
      SchedulerBinding.instance.removeTimingsCallback(capture);
      final frameTimes =
          timings
              .map(
                (f) =>
                    (f.buildDuration + f.rasterDuration).inMicroseconds / 1000,
              )
              .toList()
            ..sort();
      measurements.add({
        'transactions': count,
        'ledgerLoadMs': load.elapsedMilliseconds,
        'chartAggregationMs': calculation.elapsedMicroseconds / 1000,
        'homeFirstSettledFrameMs': firstFrame.elapsedMilliseconds,
        'historyFirstSettledFrameMs': history.elapsedMilliseconds,
        'scrollSettledMs': scroll.elapsedMilliseconds,
        'processRssBytes': ProcessInfo.currentRss,
        'measuredFrames': frameTimes.length,
        'frameBuildRasterP90Ms': frameTimes.isEmpty
            ? null
            : frameTimes[((frameTimes.length - 1) * .9).round()],
        'note': 'Android emulator debug build, synthetic in-memory database and DemoCipher. Excludes disk/Keystore startup and real network sync.',
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      store.dispose();
    }
    // Separate isolated ledger for review. No production data or credentials.
    final store = LedgerStore(AppDatabase.inMemory(), DemoCipher(), demo: true);
    await store.open();
    await store.updateSettings({'onboarded': true, 'theme': 'Light'});
    await store.put('accounts', 'preview-bank', {
      'name': 'Demo bank',
      'type': 'savings',
      'openingBalance': 1000000,
      'openingDate': dayKey(indiaNow()),
      'number': '1234',
    });
    await store.put('goals', 'preview-goal', {
      'name': 'Emergency fund',
      'target': 1000000,
      'saved': 250000,
      'date': dayKey(indiaNow().add(const Duration(days: 180))),
      'status': 'active',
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
    Future<void> open(Widget page) async {
      unawaited(openPage(tester.element(find.byType(NavigationBar)), page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await binding.takeScreenshot(name);
    }

    await shot('01-final-home');
    for (final page in <(String, Widget)>[
      ('02-accounts', const AccountsPage()),
      ('03-budget-cycle', const CyclePlanningPage()),
      ('04-savings', const SavingsPlanningPage()),
      ('05-templates', const ExpenseTemplatesPage()),
      ('06-income', const FinancialActivityPage()),
      ('07-wrapped', const WrappedPage()),
      ('08-notifications', const NotificationPreferencesPage()),
    ]) {
      await open(page.$2);
      await shot(page.$1);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await store.updateSettings({'theme': 'Dark'});
    await tester.pumpAndSettle();
    await shot('09-final-dark');
    binding.reportData = {
      ...?binding.reportData,
      'environment': 'Android emulator, isolated synthetic ledgers',
      'measurements': measurements,
    };
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    store.dispose();
  }, timeout: const Timeout(Duration(minutes: 8)));
}
