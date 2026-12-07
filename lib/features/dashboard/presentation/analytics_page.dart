import '../../../core/localization/strings.dart';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../shared/models/models.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/common.dart';
import '../../../core/services/finance_tools.dart';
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
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final stats = store.stats();
    final now = stats.now;
    final dayRows = store.entries
        .where((e) => e.confirmed && sameDay(e.date, selected))
        .toList();
    final pending = store.entries
        .where((e) => !e.deleted && ['pending', 'later'].contains(e.status))
        .toList();
    final yesterday = stats.spent(
      store.entries.where(
        (e) =>
            e.confirmed &&
            sameDay(e.date, now.subtract(const Duration(days: 1))),
      ),
    );
    final previous = store.entries
        .where(
          (e) =>
              e.confirmed &&
              sameMonth(e.date, DateTime(now.year, now.month - 1)),
        )
        .toList();
    final previousSpent = stats.spent(previous);
    final metrics = <String, String>{
      'Today': Money.formatPaise(stats.todaySpent),
      'This month': Money.formatPaise(stats.monthlySpent),
      'Yesterday': Money.formatPaise(yesterday),
      'Daily limit': Money.formatPaise(store.budgets.dayLimit(now)),
      'Monthly limit': Money.formatPaise(store.budgets.monthLimit(now)),
      'Remaining today': Money.formatPaise(
        store.budgets.dayLimit(now) - stats.todaySpent,
      ),
      'Remaining month': Money.formatPaise(stats.remaining),
      'Recommended / day': Money.formatPaise(stats.recommended),
      'Average / day': Money.formatPaise(stats.monthlySpent ~/ now.day),
      'Transactions today':
          '${stats.today.where((e) => e.type == 'expense').length}',
      'Pending approvals':
          '${pending.length} · ${Money.formatPaise(pending.fold(0, (s, e) => s + e.amount))}',
      'Month-end estimate':
          stats.month
                  .where((e) => e.consumption)
                  .map((e) => dayKey(e.date))
                  .toSet()
                  .length >=
              7
          ? Money.formatPaise(projectedWithRecurring(store, stats))
          : 'At least seven recorded dates needed',
      'Unused budget': Money.formatPaise(stats.remaining.clamp(0, 1 << 53)),
      'Previous month': Money.formatPaise(previousSpent),
      'Monthly income': Money.formatPaise(stats.income),
      'Net cash flow': Money.formatPaise(stats.income - stats.monthlySpent),
      'Savings rate': '${stats.savingsRate.toStringAsFixed(1)}%',
    };
    final daily = List<int>.filled(daysInMonth(now), 0);
    for (final e in stats.month) {
      daily[e.date.day - 1] += e.spending;
    }
    final advice = [
      'Wait a day before a non-essential purchase.',
      'Review one subscription you no longer use.',
      'Plan tomorrow’s meals before ordering.',
      'A small regular contribution beats a vague savings promise.',
      'Compare your spending with your own priorities.',
      'Keep investments separate from everyday consumption.',
      'Review your week before planning the next one.',
    ];
    return PageBody(
      title: widget.analytics
          ? 'Spending analytics'
          : 'My Expense Tracker · Your money, at a glance.',
      actions: [
        IconButton(
          tooltip: 'Pending approvals',
          onPressed: () => openPage(context, const ApprovalsPage()),
          icon: Badge(
            label: AppText('${pending.length}'),
            child: const Icon(Icons.pending_actions),
          ),
        ),
      ],
      children: [
        if (store.demo)
          const Card(
            color: Color(0xffffe0a0),
            child: Padding(
              padding: EdgeInsets.all(12),
              child: AppText(
                'DEMO MODE · Synthetic data in an isolated in-memory database. Google connections are disabled.',
                style: TextStyle(color: Colors.black),
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, c) {
            final count = c.maxWidth > 900
                ? 4
                : c.maxWidth > 550
                ? 3
                : 2;
            return Wrap(
              children: [
                for (final m in metrics.entries)
                  SizedBox(
                    width: c.maxWidth / count,
                    child: Metric(
                      m.key,
                      m.value,
                      color: m.key == 'Today'
                          ? budgetColor(
                              stats.todaySpent,
                              store.budgets.dayLimit(now),
                            )
                          : null,
                    ),
                  ),
              ],
            );
          },
        ),
        const AppText(
          'Unused spending budget is not an actual savings contribution. Projections are estimates.',
        ),
        if (stats.month
                    .where((e) => e.consumption)
                    .map((e) => dayKey(e.date))
                    .toSet()
                    .length >=
                7 &&
            projectedWithRecurring(store, stats) >
                store.budgets.monthLimit(now))
          const Card(
            child: ListTile(
              leading: Icon(Icons.warning_amber, color: Colors.orange),
              title: AppText(
                'Current spending rate may exceed your monthly budget. Review non-essential purchases.',
              ),
            ),
          ),
        const SizedBox(height: 12),
        AppText(
          'Monthly budget utilization',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        LinearProgressIndicator(
          minHeight: 10,
          value: (stats.monthlySpent / store.budgets.monthLimit(now)).clamp(
            0.0,
            1.0,
          ),
          color: budgetColor(stats.monthlySpent, store.budgets.monthLimit(now)),
        ),
        ListTile(
          title: const AppText('Daily spending by category'),
          subtitle: AppText(dayKey(selected)),
          trailing: const Icon(Icons.calendar_today),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: selected,
              firstDate: DateTime(2000),
              lastDate: now,
            );
            if (d != null && mounted) setState(() => selected = d);
          },
        ),
        categoryChart(context, stats.categories(dayRows), date: selected),
        AppText(
          'Daily spending · ${monthKey(now)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: daysInMonth(now) * 24.0,
            height: 220,
            child: BarChart(
              BarChartData(
                minY: 0,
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
                      getTitlesWidget: (v, meta) => AppText(
                        '${v.toInt() + 1}',
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchCallback: (event, response) {
                    if (event is FlTapUpEvent && response?.spot != null) {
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
                          toY: (daily[i] / 100).clamp(0, double.infinity),
                          color: budgetColor(
                            daily[i],
                            store.budgets.dayLimit(
                              DateTime(now.year, now.month, i + 1),
                            ),
                          ),
                          width: 12,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        AppText(
          'Monthly category breakdown',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        categoryChart(context, stats.categories(stats.month)),
        AppText(
          'Cumulative spending',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 220,
          child: LineChart(
            LineChartData(
              minY: 0,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: const FlTitlesData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < now.day; i++)
                      FlSpot(
                        i + 1,
                        daily.take(i + 1).fold<int>(0, (s, v) => s + v) / 100,
                      ),
                  ],
                  color: Theme.of(context).colorScheme.primary,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: .1),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Metric(
          'Current vs previous month',
          previousSpent == 0
              ? 'No previous-month baseline'
              : '${((stats.monthlySpent - previousSpent) * 100 / previousSpent).toStringAsFixed(1)}%',
          subtitle: 'Current month-to-date versus the full previous month.',
        ),
        const SizedBox(height: 12),
        AppText(
          'Spending calendar',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (var d = 1; d <= daysInMonth(now); d++)
              Tooltip(
                message:
                    '${dayKey(DateTime(now.year, now.month, d))}: ${Money.formatPaise(daily[d - 1])}',
                child: InkWell(
                  onTap: () => openPage(
                    context,
                    TransactionsPage(date: DateTime(now.year, now.month, d)),
                  ),
                  child: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: d > now.day
                          ? Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                          : daily[d - 1] == 0
                          ? Colors.green.withValues(alpha: .15)
                          : budgetColor(
                              daily[d - 1],
                              store.budgets.dayLimit(
                                DateTime(now.year, now.month, d),
                              ),
                            ).withValues(alpha: .4),
                    ),
                    child: AppText('$d'),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.lightbulb_outline),
            title: const AppText('Daily financial advice'),
            subtitle: AppText(
              advice[now.difference(DateTime(2020)).inDays % advice.length],
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => openPage(context, const GoalsPage()),
              child: const AppText('Savings goals'),
            ),
            OutlinedButton(
              onPressed: () => openPage(context, const RecurringPage()),
              child: const AppText('Subscriptions'),
            ),
            OutlinedButton(
              onPressed: () => openPage(context, const ReportsPage()),
              child: const AppText('Reports'),
            ),
            OutlinedButton(
              onPressed: () => openPage(context, const ChallengesPage()),
              child: const AppText('Challenges'),
            ),
            OutlinedButton(
              onPressed: () => openPage(context, const ToolsPage()),
              child: const AppText('Purchase tools'),
            ),
          ],
        ),
      ],
    );
  }

  Widget categoryChart(
    BuildContext context,
    Map<String, int> totals, {
    DateTime? date,
  }) {
    final store = LedgerScope.of(context).store;
    final rows = totals.entries.where((e) => e.value > 0).toList();
    final total = rows.fold<int>(0, (s, e) => s + e.value);
    final colors = [
      Colors.teal,
      Colors.orange,
      Colors.indigo,
      Colors.pink,
      Colors.blue,
      Colors.purple,
      Colors.brown,
    ];
    if (rows.isEmpty) return empty('No spending recorded for this period.');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SizedBox(
              height: 230,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 45,
                  sections: [
                    for (var i = 0; i < rows.length; i++)
                      PieChartSectionData(
                        value: rows[i].value.toDouble(),
                        color: colors[i % colors.length],
                        title: '${(rows[i].value * 100 / total).round()}%',
                        radius: 55,
                        titleStyle: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      final i =
                          response?.touchedSection?.touchedSectionIndex ?? -1;
                      if (event is FlTapUpEvent && i >= 0 && i < rows.length) {
                        openPage(
                          context,
                          TransactionsPage(category: rows[i].key, date: date),
                        );
                      }
                    },
                  ),
                ),
              ),
            ),
            for (var i = 0; i < rows.length; i++)
              ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 7,
                  backgroundColor: colors[i % colors.length],
                ),
                title: AppText(store.categories[rows[i].key] ?? rows[i].key),
                trailing: AppText(
                  '${Money.formatPaise(rows[i].value)} · ${(rows[i].value * 100 / total).toStringAsFixed(1)}%',
                ),
                onTap: () => openPage(
                  context,
                  TransactionsPage(category: rows[i].key, date: date),
                ),
              ),
          ],
        ),
      ),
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
