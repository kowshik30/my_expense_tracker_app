import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';

/// Shared presentation for daily and monthly category totals. Aggregation stays
/// with the caller so both charts use the ledger's confirmed-consumption rules.
class CategorySpendingCard extends StatelessWidget {
  const CategorySpendingCard({
    super.key,
    required this.title,
    required this.selector,
    required this.totalPaise,
    required this.totals,
    required this.categoryNames,
    required this.onCategorySelected,
    required this.chartKey,
    required this.totalKey,
    required this.emptyMessage,
    required this.semanticLabel,
    this.showPercentages = false,
    this.subtitle,
  });
  final String title, emptyMessage, semanticLabel;
  final Widget selector;
  final int totalPaise;
  final Map<String, int> totals;
  final Map<String, String> categoryNames;
  final ValueChanged<String> onCategorySelected;
  final Key chartKey, totalKey;
  final bool showPercentages;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chartColors = AppTheme.colors(context).chartColors;
    final categories = totals.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    void select(int i) {
      HapticFeedback.selectionClick();
      onCategorySelected(categories[i].key);
    }

    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 370 ? 18 : 22,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                selector,
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              height: 166,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Semantics(
                    label:
                        '$semanticLabel spending ${Money.formatPaise(totalPaise)}',
                    child: PieChart(
                      key: chartKey,
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.easeOutCubic,
                      PieChartData(
                        centerSpaceRadius: 58,
                        sectionsSpace: categories.length < 2 ? 0 : 4,
                        startDegreeOffset: 270,
                        sections: categories.isEmpty
                            ? [
                                PieChartSectionData(
                                  value: 1,
                                  color: scheme.outlineVariant,
                                  radius: 17,
                                  showTitle: false,
                                ),
                              ]
                            : [
                                for (var i = 0; i < categories.length; i++)
                                  PieChartSectionData(
                                    value: categories[i].value.toDouble(),
                                    color: chartColors[i % chartColors.length],
                                    radius: 19,
                                    showTitle: false,
                                  ),
                              ],
                        pieTouchData: PieTouchData(
                          touchCallback: (event, response) {
                            final index =
                                response?.touchedSection?.touchedSectionIndex ??
                                -1;
                            if (event is FlTapUpEvent &&
                                index >= 0 &&
                                index < categories.length) {
                              select(index);
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'TOTAL SPENT',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 112,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              Money.formatPaise(totalPaise),
                              key: totalKey,
                              style: TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (categories.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Center(
                  child: Text(
                    emptyMessage,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontSize: 14,
                      height: 1.6,
                    ),
                  ),
                ),
              ),
            for (var i = 0; i < categories.length; i++)
              InkWell(
                key: ValueKey(
                  '${chartKey.toString()}-category-${categories[i].key}',
                ),
                borderRadius: BorderRadius.circular(12),
                onTap: () => select(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final stacked =
                          constraints.maxWidth < 340 ||
                          MediaQuery.textScalerOf(context).scale(1) > 1.25;
                      final amount =
                          '${Money.formatPaise(categories[i].value)}${showPercentages ? ' · ${(categories[i].value * 100 / categories.fold<int>(0, (sum, item) => sum + item.value)).toStringAsFixed(1)}%' : ''}';
                      return Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: chartColors[i % chartColors.length],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  categoryNames[categories[i].key] ??
                                      categories[i].key,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (stacked)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      amount,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (!stacked)
                            Text(
                              amount,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<DateTime?> pickSpendingMonth(
  BuildContext context,
  DateTime initial,
) async {
  var year = initial.year;
  return showDialog<DateTime>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Previous year',
              onPressed: () => setDialogState(() => year--),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('$year'),
            IconButton(
              tooltip: 'Next year',
              onPressed: () => setDialogState(() => year++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        content: SizedBox(
          width: 300,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var m = 1; m <= 12; m++)
                SizedBox(
                  width: 80,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor:
                          m == initial.month && year == initial.year
                          ? Theme.of(context).colorScheme.primary
                                .withValues(alpha: .1)
                          : null,
                    ),
                    onPressed: () => Navigator.pop(context, DateTime(year, m)),
                    child: Text(DateFormat.MMM().format(DateTime(year, m))),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
