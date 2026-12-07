export 'analytics_page.dart' show projectedWithRecurring;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/category_spending_card.dart';
import '../../expenses/presentation/quick_expense_sheet.dart';
import '../../transactions/presentation/transactions.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime selectedDay = indiaNow(), selectedMonth = indiaNow();
  int? touchedDay;
  Future<void> chooseMonth() async {
    final result = await pickSpendingMonth(context, selectedMonth);
    if (result != null && mounted) {
      setState(() {
        selectedMonth = result;
        touchedDay = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final scheme = Theme.of(context).colorScheme;
    final now = indiaNow();
    final dayRows = store.entries.where(
      (e) => e.consumption && sameDay(e.date, selectedDay),
    );
    final totals = store.stats().categories(dayRows);
    final dayTotal = dayRows.fold<int>(0, (sum, e) => sum + e.spending);
    final monthlyRows = store.entries.where(
      (e) =>
          e.consumption &&
          sameMonth(e.date, selectedMonth) &&
          (!sameMonth(selectedMonth, now) || !e.date.isAfter(now)),
    );
    final monthTotal = monthlyRows.fold<int>(0, (sum, e) => sum + e.spending);
    final budget = store.budgets.monthLimit(selectedMonth);
    final daily = List<int>.filled(daysInMonth(selectedMonth), 0);
    for (final e in monthlyRows) {
      daily[e.date.day - 1] += e.spending;
    }
    final compact = MediaQuery.sizeOf(context).width < 370;
    Widget section(String title, Widget selector, List<Widget> children) =>
        Card(
          child: Padding(
            padding: EdgeInsets.all(compact ? 18 : 22),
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
                ...children,
              ],
            ),
          ),
        );
    final todayCard = CategorySpendingCard(
      title: sameDay(selectedDay, now) ? 'Today’s spending' : 'Daily spending',
      selector: _DatePill(
        label: sameDay(selectedDay, now)
            ? 'Today'
            : DateFormat('d MMM').format(selectedDay),
        icon: Icons.calendar_today_outlined,
        onTap: () async {
          final date = await showDatePicker(
            context: context,
            initialDate: selectedDay,
            firstDate: DateTime(2000),
            lastDate: now,
          );
          if (date != null && mounted) setState(() => selectedDay = date);
        },
      ),
      totalPaise: dayTotal,
      totals: totals,
      categoryNames: store.categories,
      onCategorySelected: (category) => openPage(
        context,
        TransactionsPage(category: category, date: selectedDay),
      ),
      chartKey: const ValueKey('today-donut'),
      totalKey: const ValueKey('today-total'),
      emptyMessage: 'No expenses yet. Make your first entry below.',
      semanticLabel: DateFormat.yMMMd().format(selectedDay),
    );
    final monthCard = section(
      'Monthly spending',
      _DatePill(
        label: DateFormat('MMM yyyy').format(selectedMonth),
        icon: Icons.expand_more,
        onTap: chooseMonth,
      ),
      [
        const SizedBox(height: 14),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              Money.formatPaise(monthTotal),
              key: const ValueKey('month-total'),
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontSize: 29),
            ),
            Text(
              store.budgets.cycleStartDay == 1
                  ? 'of ${Money.formatPaise(budget)} budget'
                  : 'Calendar month; salary-cycle budget is shown in Budgets',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (store.budgets.cycleStartDay == 1)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              minHeight: 4,
              value: budget <= 0 ? 0 : (monthTotal / budget).clamp(0.0, 1.0),
              backgroundColor: scheme.outlineVariant,
              color: monthTotal > budget
                  ? const Color(0xFFBD445F)
                  : scheme.primary,
            ),
          ),
        const SizedBox(height: 24),
        SizedBox(
          height: 112,
          child: BarChart(
            key: const ValueKey('monthly-bars'),
            duration: const Duration(milliseconds: 350),
            BarChartData(
              minY: 0,
              alignment: BarChartAlignment.spaceBetween,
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
                    reservedSize: 25,
                    getTitlesWidget: (value, meta) {
                      final day = value.toInt() + 1;
                      final today =
                          sameMonth(now, selectedMonth) && day == now.day;
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          today
                              ? '$day'
                              : day == 1 ||
                                    (day % 5 == 0 && day < daily.length - 2) ||
                                    day == daily.length
                              ? '$day'
                              : '',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 9,
                            fontWeight: today
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: today
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchCallback: (event, response) {
                  if (event is FlTapUpEvent && response?.spot != null) {
                    HapticFeedback.selectionClick();
                    setState(
                      () =>
                          touchedDay = response!.spot!.touchedBarGroupIndex + 1,
                    );
                  }
                },
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                      BarTooltipItem(
                        '${group.x + 1} ${DateFormat.MMM().format(selectedMonth)}\n${Money.formatPaise(daily[group.x])}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < daily.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: (daily[i] / 100).clamp(0, double.infinity),
                        width: compact ? 5 : 6,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                        color: touchedDay == i + 1
                            ? scheme.primary
                            : sameMonth(now, selectedMonth) && i + 1 == now.day
                            ? AppTheme.mint
                            : scheme.primary.withValues(alpha: .25),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (touchedDay != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${touchedDay!} ${DateFormat.MMM().format(selectedMonth)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  Money.formatPaise(daily[touchedDay! - 1]),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Expense Tracker'),
        actions: [
          if (store.demo)
            const Padding(
              padding: EdgeInsets.only(right: 24),
              child: Center(
                child: Text(
                  'DEMO',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('add-expense'),
              onPressed: () => showQuickExpenseSheet(context),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: const Text('Add Expense'),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Column(
                  children: [
                    if (constraints.maxWidth >= 740)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: todayCard),
                          const SizedBox(width: 20),
                          Expanded(child: monthCard),
                        ],
                      )
                    else ...[
                      todayCard,
                      const SizedBox(height: 16),
                      monthCard,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DatePill extends StatelessWidget {
  const _DatePill({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            icon,
            size: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    ),
  );
}
