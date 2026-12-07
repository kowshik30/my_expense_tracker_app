import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';
import 'package:my_expense_tracker/core/theme/app_theme.dart';
import 'package:my_expense_tracker/features/dashboard/presentation/analytics_page.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';

void main() {
  test('both theme extensions expose the exact financial colours and readable contrast', () {
    double luminance(Color c) => c.computeLuminance();
    double contrast(Color a, Color b) {
      final x = luminance(a), y = luminance(b);
      return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
    }

    for (final row in [
      (
        AppTheme.light(),
        [
          0xFF047857,
          0xFF10B981,
          0xFFD1FAE5,
          0xFFF8FAFC,
          0xFFFFFFFF,
          0xFF0F172A,
          0xFF64748B,
          0xFF047857,
          0xFFDC2626,
          0xFFB45309,
          0xFFE2E8F0,
        ],
      ),
      (
        AppTheme.dark(),
        [
          0xFF34D399,
          0xFF10B981,
          0xFF064E3B,
          0xFF0F172A,
          0xFF1E293B,
          0xFFF8FAFC,
          0xFF94A3B8,
          0xFF34D399,
          0xFFF87171,
          0xFFFBBF24,
          0xFF334155,
        ],
      ),
    ]) {
      final c = row.$1.extension<FinanceColors>()!;
      expect(
        [
          c.primary,
          c.secondary,
          c.accent,
          c.background,
          c.surface,
          c.text,
          c.secondaryText,
          c.income,
          c.expenses,
          c.warning,
          c.border,
        ].map((v) => v.toARGB32()),
        row.$2,
      );
      for (final text in [
        c.text,
        c.secondaryText,
        c.income,
        c.expenses,
        c.warning,
      ]) {
        expect(contrast(text, c.surface), greaterThanOrEqualTo(4.5));
      }
      expect(
        contrast(row.$1.colorScheme.onPrimary, c.primary),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
  test('theme preference survives a database close and reopen without modifying transactions', () async {
    final directory = await Directory.systemTemp.createTemp(
      'emerald-appearance-',
    );
    final file = File('${directory.path}/ledger.sqlite');
    final first = LedgerStore(
      AppDatabase.testing(NativeDatabase(file)),
      DemoCipher(),
    );
    await first.open();
    await first.save(
      Entry(id: 'preserve-entry', amount: 12500, merchant: 'Test merchant'),
    );
    final snapshot = jsonEncode(first.entries.map((e) => e.toJson()).toList());
    await first.updateSettings({'theme': 'Dark'});
    await first.db.close();
    first.dispose();
    final second = LedgerStore(
      AppDatabase.testing(NativeDatabase(file)),
      DemoCipher(),
    );
    try {
      await second.open();
      expect(second.settings['theme'], 'Dark');
      expect(
        jsonEncode(second.entries.map((e) => e.toJson()).toList()),
        snapshot,
      );
    } finally {
      await second.db.close();
      second.dispose();
      await directory.delete(recursive: true);
    }
  });
  testWidgets(
    'default is light even on a dark device; Settings switches instantly and retains navigation',
    (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await store.open();
      await store.updateSettings({'onboarded': true});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [ledgerProvider.overrideWith((ref) async => store)],
          child: const MyExpenseTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.light,
      );
      final appState = tester.state(find.byType(LoadedApp));
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      final vertical = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      for (final mode in ['Dark', 'Light']) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('appearance-$mode')),
          250,
          scrollable: vertical,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('appearance-$mode')));
        await tester.pumpAndSettle();
        expect(store.settings['theme'], mode);
        final context = tester.element(find.byType(NavigationBar));
        expect(
          Theme.of(context).brightness,
          mode == 'Dark' ? Brightness.dark : Brightness.light,
        );
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          3,
        );
        expect(tester.state(find.byType(LoadedApp)), same(appState));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      store.dispose();
    },
  );
  test('light theme uses the requested surface, text and progress palette', () {
    final theme = AppTheme.light();
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF8FAFC));
    expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
    expect(theme.cardTheme.color, const Color(0xFFFFFFFF));
    expect(theme.colorScheme.primary, const Color(0xFF047857));
    expect(theme.colorScheme.onPrimary, Colors.white);
    expect(theme.colorScheme.onSurface, const Color(0xFF0F172A));
    expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF64748B));
    expect(
      theme.progressIndicatorTheme.linearTrackColor,
      const Color(0xFFD1FAE5),
    );
  });
  for (final scenario in <(double, double, bool)>[
    (320, 1, false),
    (390, 1, false),
    (800, 1, false),
    (320, 2, false),
    (390, 1, true),
  ]) {
    testWidgets(
      'analytics remains usable at width ${scenario.$1}, text scale ${scenario.$2}, dark ${scenario.$3}',
      (tester) async {
        tester.view.physicalSize = Size(scenario.$1, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = LedgerStore(
          AppDatabase.inMemory(),
          DemoCipher(),
          demo: true,
        );
        await store.open();
        final google = GoogleService(store);
        await tester.pumpWidget(
          MaterialApp(
            theme: scenario.$3 ? AppTheme.dark() : AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scenario.$2)),
              child: child!,
            ),
            home: LedgerScope(
              store: store,
              google: google,
              notifications: NotificationService(),
              child: const AdvancedAnalyticsPage(analytics: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final vertical = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('analytics-metric-Today')),
          200,
          scrollable: vertical,
        );
        await tester.pumpAndSettle();
        final boxes =
            ['Today', 'This month', 'Remaining today', 'Recommended / day']
                .map(
                  (label) => tester.getRect(
                    find.byKey(ValueKey('analytics-metric-$label')),
                  ),
                )
                .toList();
        for (var i = 0; i < boxes.length; i++) {
          expect(boxes[i].left, greaterThanOrEqualTo(0));
          expect(boxes[i].right, lessThanOrEqualTo(scenario.$1));
          for (var j = i + 1; j < boxes.length; j++) {
            expect(boxes[i].overlaps(boxes[j]), false);
          }
        }
        await tester.scrollUntilVisible(
          find.text('Purchase tools'),
          300,
          scrollable: vertical,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('More details'),
          -300,
          scrollable: vertical,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        expect(find.text('Net cash flow this month'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        google.dispose();
        store.dispose();
      },
    );
  }
}
