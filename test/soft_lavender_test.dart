import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';
import 'package:my_expense_tracker/core/theme/app_theme.dart';
import 'package:my_expense_tracker/features/dashboard/presentation/analytics_page.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';

void main() {
  test('light theme uses the requested surface, text and progress palette', () {
    final theme = AppTheme.light();
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F1F8));
    expect(theme.colorScheme.surface, const Color(0xFFFDFCFF));
    expect(theme.cardTheme.color, const Color(0xFFFDFCFF));
    expect(theme.colorScheme.primary, const Color(0xFF79649D));
    expect(theme.colorScheme.onPrimary, Colors.white);
    expect(theme.colorScheme.onSurface, const Color(0xFF3C3448));
    expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF756981));
    expect(
      theme.progressIndicatorTheme.linearTrackColor,
      const Color(0xFFE8E1F0),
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
