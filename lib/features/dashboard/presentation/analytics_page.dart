import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/category_spending_card.dart';
import '../../../core/services/finance_tools.dart';
import '../../../core/services/financial_foundation.dart';
import '../../transactions/presentation/transactions.dart';
import '../../planning/presentation/planning.dart';
import '../../reports/presentation/reports.dart';

class AdvancedAnalyticsPage extends StatefulWidget {
  const AdvancedAnalyticsPage({super.key, this.analytics = false});
  final bool analytics;
  @override
  State<AdvancedAnalyticsPage> createState() => _AdvancedAnalyticsPageState();
}

class _AdvancedAnalyticsPageState extends State<AdvancedAnalyticsPage> {
  DateTime selected = indiaNow();

  Widget section(
    BuildContext context,
    String title,
    String subtitle,
    List<Widget> children,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    ),
  );

  Widget overview(Map<String, String> metrics) => LayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
      final columns = largeText || constraints.maxWidth < 340
          ? 1
          : constraints.maxWidth >= 800
          ? 4
          : 2;
      final items = metrics.entries.toList();
      return Column(
        children: [
          for (var start = 0; start < items.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < columns; col++) ...[
                    if (col > 0) const SizedBox(width: 12),
                    Expanded(
                      child: start + col >= items.length
                          ? const SizedBox.shrink()
                          : Card(
                              key: ValueKey(
                                'analytics-metric-${items[start + col].key}',
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      items[start + col].key,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      items[start + col].value,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(fontSize: 24),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final stats = store.stats(), now = store.stats().now;
    final scheme = Theme.of(context).colorScheme;
    final smart = SmartBudget(store, at: now);
    final cycle = store.budgets.cycle(now);
    final cycleSpent = FinancialLedger(store).cycleSpent(now);
    final cycleLimit = store.budgets.monthLimit(cycle.start);
    final pending = store.entries
        .where((e) => !e.deleted && ['pending', 'later'].contains(e.status))
        .toList();
    final previousMonth = DateTime(now.year, now.month - 1);
    final previousSpent = stats.spent(
      store.entries.where(
        (e) => e.confirmed && sameMonth(e.date, previousMonth),
      ),
    );
    final yesterday = stats.spent(
      store.entries.where(
        (e) =>
            e.confirmed &&
            sameDay(e.date, now.subtract(const Duration(days: 1))),
      ),
    );
    final dayRows = store.entries.where(
      (e) => e.confirmed && sameDay(e.date, selected),
    );
    final recordedDates = stats.month
        .where((e) => e.consumption)
        .map((e) => dayKey(e.date))
        .toSet()
        .length;
    final projected = recordedDates >= 7
        ? projectedWithRecurring(store, stats)
        : null;
    final daily = List<int>.filled(daysInMonth(now), 0);
    for (final e in stats.month) {
      daily[e.date.day - 1] += e.spending;
    }
    final cumulative = <double>[];
    var running = 0;
    for (var i = 0; i < now.day; i++) {
      running += daily[i];
      cumulative.add(running / 100);
    }
    final metrics = <String, String>{
      'Today': Money.formatPaise(stats.todaySpent),
      'This month': Money.formatPaise(stats.monthlySpent),
      'Remaining today': Money.formatPaise(smart.effective - smart.spentToday),
      'Recommended / day': Money.formatPaise(smart.recommended),
    };
    final details = <String, String>{
      'Yesterday': Money.formatPaise(yesterday),
      'Configured daily limit': Money.formatPaise(smart.configured),
      'Active-cycle limit': Money.formatPaise(cycleLimit),
      'Remaining active-cycle budget': Money.formatPaise(
        cycleLimit - cycleSpent,
      ),
      'Average per calendar day': Money.formatPaise(
        stats.monthlySpent ~/ now.day,
      ),
      'Transactions today':
          '${stats.today.where((e) => e.type == 'expense').length}',
      'Pending approvals':
          '${pending.length} · ${Money.formatPaise(pending.fold<int>(0, (s, e) => s + e.amount))}',
      'Month-end estimate': projected == null
          ? 'At least seven recorded dates needed'
          : Money.formatPaise(projected),
      'Unused active-cycle budget': Money.formatPaise(
        math.max(0, cycleLimit - cycleSpent),
      ),
      'Previous full calendar month': Money.formatPaise(previousSpent),
      'Monthly income': Money.formatPaise(stats.income),
      'Net cash flow this month': Money.formatPaise(
        FinanceActions(store).cashFlow(
          DateTime(now.year, now.month),
          DateTime(now.year, now.month, now.day + 1),
        ),
      ),
      'Savings rate': stats.income == 0
          ? 'No income recorded'
          : '${stats.savingsRate.toStringAsFixed(1)}%',
      'Current vs previous month': previousSpent == 0
          ? 'No previous-month baseline'
          : '${((stats.monthlySpent - previousSpent) * 100 / previousSpent).toStringAsFixed(1)}% (month to date vs previous full month)',
    };
    final advice = [
      'Wait a day before a non-essential purchase.',
      'Review one subscription you no longer use.',
      'Plan tomorrow’s meals before ordering.',
      'A small regular contribution beats a vague savings promise.',
      'Compare your spending with your own priorities.',
      'Keep investments separate from everyday consumption.',
      'Review your week before planning the next one.',
    ];
    final noAnimation = MediaQuery.disableAnimationsOf(context);
    return PageBody(
      title: 'Spending analytics',
      spacing: 20,
      actions: [
        IconButton(
          tooltip: 'Pending approvals',
          onPressed: () => openPage(context, const ApprovalsPage()),
          icon: Badge(
            isLabelVisible: pending.isNotEmpty,
            backgroundColor: scheme.primary,
            textColor: scheme.onPrimary,
            label: Text('${pending.length}'),
            child: const Icon(Icons.pending_actions_outlined),
          ),
        ),
      ],
      children: [
        if (store.demo)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Demo preview · Synthetic records, separate from your private ledger.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        Text(
          'A little clarity for your spending',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          'Calendar month ${monthKey(now)} · Confirmed transactions',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        overview(metrics),
        section(
          context,
          'Your budget, at a glance',
          '${dayKey(cycle.start)} to ${dayKey(cycle.end.subtract(const Duration(days: 1)))}',
          [
            Text(
              '${Money.formatPaise(cycleSpent)} of ${Money.formatPaise(cycleLimit)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              key: const ValueKey('analytics-budget-progress'),
              minHeight: 8,
              value: cycleLimit <= 0
                  ? 0
                  : (cycleSpent / cycleLimit).clamp(0.0, 1.0),
            ),
            const SizedBox(height: 12),
            Text(
              cycleLimit <= 0
                  ? 'Set a cycle budget in Budgets when you are ready.'
                  : cycleSpent > cycleLimit
                  ? '${Money.formatPaise(cycleSpent - cycleLimit)} above the recorded limit. Take a moment to review.'
                  : '${Money.formatPaise(cycleLimit - cycleSpent)} remaining in this budget cycle.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Unused budget is not a savings contribution. Charts below use calendar months.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        CategorySpendingCard(
          title: 'Daily spending by category',
          subtitle: dayKey(selected),
          selector: IconButton(
            tooltip: 'Choose spending date',
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: selected,
                firstDate: DateTime(2000),
                lastDate: now,
              );
              if (date != null && mounted) setState(() => selected = date);
            },
          ),
          totalPaise: stats.spent(dayRows),
          totals: stats.categories(dayRows),
          categoryNames: store.categories,
          onCategorySelected: (category) => openPage(
            context,
            TransactionsPage(category: category, date: selected),
          ),
          chartKey: const ValueKey('analytics-daily-donut'),
          totalKey: const ValueKey('analytics-daily-total'),
          emptyMessage: 'No spending recorded on ${dayKey(selected)}.',
          semanticLabel: dayKey(selected),
          showPercentages: true,
        ),
        section(
          context,
          'Daily spending',
          'Swipe to explore dates. Tap a bar to view its transactions.',
          [
            if (daily.every((v) => v == 0))
              empty('No spending recorded this month.')
            else
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: math.max(constraints.maxWidth, daily.length * 18.0),
                    height: 190,
                    child: BarChart(
                      key: const ValueKey('analytics-daily-bars'),
                      duration: noAnimation
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      BarChartData(
                        minY: math.min(0, daily.reduce(math.min)) / 100,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              getTitlesWidget: (value, meta) {
                                final day = value.toInt() + 1;
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    day == 1 || day % 5 == 0 || day == now.day
                                        ? '$day'
                                        : '',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontSize: 10),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barTouchData: BarTouchData(
                          touchCallback: (event, response) {
                            if (event is FlTapUpEvent &&
                                response?.spot != null) {
                              openPage(
                                context,
                                TransactionsPage(
                                  date: DateTime(
                                    now.year,
                                    now.month,
                                    response!.spot!.touchedBarGroupIndex + 1,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                        barGroups: [
                          for (var i = 0; i < daily.length; i++)
                            BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: daily[i] / 100,
                                  color: i + 1 == now.day
                                      ? scheme.primary
                                      : AppTheme.colors(context).chartBar,
                                  width: 9,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        CategorySpendingCard(
          title: 'Monthly category breakdown',
          subtitle: 'Calendar month ${monthKey(now)}',
          selector: const Icon(Icons.donut_large_outlined, size: 20),
          totalPaise: stats.monthlySpent,
          totals: stats.categories(stats.month),
          categoryNames: store.categories,
          onCategorySelected: (category) =>
              openPage(context, TransactionsPage(category: category)),
          chartKey: const ValueKey('analytics-monthly-donut'),
          totalKey: const ValueKey('analytics-monthly-total'),
          emptyMessage:
              'Your category breakdown will appear as you record spending.',
          semanticLabel: monthKey(now),
          showPercentages: true,
        ),
        section(
          context,
          'Cumulative spending',
          'How recorded spending adds up across ${monthKey(now)}.',
          [
            if (daily.every((v) => v == 0))
              empty('Add an expense to start your spending timeline.')
            else
              SizedBox(
                height: 190,
                child: LineChart(
                  key: const ValueKey('analytics-cumulative-line'),
                  duration: noAnimation
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  LineChartData(
                    minY: math.min(0.0, cumulative.reduce(math.min)),
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < cumulative.length; i++)
                            FlSpot(i + 1.0, cumulative[i]),
                        ],
                        color: scheme.primary,
                        barWidth: 3,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(
                          show: true,
                          color: AppTheme.colors(context).chart
                              .withValues(alpha: .16),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        section(
          context,
          'Spending calendar',
          'Tap a date to review its transactions. Blank dates mean no recorded spending.',
          [
            LayoutBuilder(
              builder: (context, constraints) {
                final width = (constraints.maxWidth - 36) / 7;
                final offset = DateTime(now.year, now.month).weekday - 1;
                return Wrap(
                  spacing: 6,
                  runSpacing: 8,
                  children: [
                    for (final day in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                      SizedBox(
                        width: width,
                        child: Text(
                          day,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    for (var i = 0; i < offset; i++)
                      SizedBox(width: width, height: 44),
                    for (var day = 1; day <= daily.length; day++)
                      SizedBox(
                        width: width,
                        height: 44,
                        child: Tooltip(
                          message:
                              '${dayKey(DateTime(now.year, now.month, day))}: ${Money.formatPaise(daily[day - 1])}',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => openPage(
                              context,
                              TransactionsPage(
                                date: DateTime(now.year, now.month, day),
                              ),
                            ),
                            child: Container(
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: day > now.day || daily[day - 1] == 0
                                    ? scheme.surfaceContainerHighest
                                    : budgetColor(
                                        context,
                                        daily[day - 1],
                                        store.budgets.dayLimit(
                                          DateTime(now.year, now.month, day),
                                        ),
                                      ).withValues(alpha: .15),
                                border: day == now.day
                                    ? Border.all(color: scheme.primary)
                                    : null,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Text(
                                    '$day',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
        Card(
          child: ExpansionTile(
            key: const ValueKey('analytics-details'),
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 8,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            title: const Text('More details'),
            subtitle: const Text('Comparisons, income and projections'),
            children: [
              for (final entry in details.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Text(
                          entry.key,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 4,
                        child: Text(entry.value, textAlign: TextAlign.end),
                      ),
                    ],
                  ),
                ),
              if (projected != null &&
                  projected > store.budgets.monthLimit(now))
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Your recorded pace may exceed the calendar-month budget. Consider reviewing upcoming purchases.',
                  ),
                ),
            ],
          ),
        ),
        section(
          context,
          'A small step for today',
          'Financial habits grow one decision at a time.',
          [Text(advice[now.difference(DateTime(2020)).inDays % advice.length])],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (final item in <(String, Widget)>[
              ('Savings goals', const GoalsPage()),
              ('Subscriptions', const RecurringPage()),
              ('Reports', const ReportsPage()),
              ('Challenges', const ChallengesPage()),
              ('Purchase tools', const ToolsPage()),
            ])
              OutlinedButton(
                onPressed: () => openPage(context, item.$2),
                child: Text(item.$1),
              ),
          ],
        ),
      ],
    );
  }
}

int projectedWithRecurring(dynamic store, LedgerStats stats) {
  final now = stats.now;
  var known = 0;
  for (final r in store.list('recurring') as List<Map<String, dynamic>>) {
    if (r['status'] != 'active' ||
        r['deleted'] == true ||
        r['kind'] == 'credit-card') {
      continue;
    }
    for (final due in occurrences(
      r,
      DateTime(now.year, now.month, now.day),
      DateTime(now.year, now.month + 1),
    )) {
      if (!stats.month.any(
        (e) => SmartBudget(store, at: now).paymentMatches(r, e, due),
      )) {
        known += r['amount'] as int;
      }
    }
  }
  final variable = stats.month
      .where((e) => !e.recurring)
      .fold<int>(0, (s, e) => s + e.spending);
  final recordedRecurring = stats.month
      .where((e) => e.recurring)
      .fold<int>(0, (s, e) => s + e.spending);
  return (variable * daysInMonth(now) / now.day).round() +
      recordedRecurring +
      known;
}
