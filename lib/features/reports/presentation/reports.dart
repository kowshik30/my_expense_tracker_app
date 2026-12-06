import '../../../core/services/finance_tools.dart';
import '../../../core/localization/strings.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../shared/models/models.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/common.dart';
import '../../dashboard/presentation/analytics_page.dart';

List<String> spendingInsights(dynamic store) {
  final stats = store.stats() as LedgerStats;
  final now = stats.now;
  final category = stats.categories(stats.month);
  final ordered = category.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final previous = store.entries
      .where(
        (Entry e) =>
            e.confirmed && sameMonth(e.date, DateTime(now.year, now.month - 1)),
      )
      .cast<Entry>();
  final previousCategories = stats.categories(previous);
  final food = category['food'] ?? 0;
  final previousFood = previousCategories['food'] ?? 0;
  final online = stats.month
      .where(
        (e) =>
            e.type == 'expense' &&
            RegExp('swiggy|zomato', caseSensitive: false).hasMatch(e.merchant),
      )
      .length;
  final weekend = stats.spent(stats.month.where((e) => e.date.weekday >= 6));
  final weekday = stats.spent(stats.month.where((e) => e.date.weekday < 6));
  final weekendDays = List.generate(
    now.day,
    (i) => DateTime(now.year, now.month, i + 1),
  ).where((d) => d.weekday >= 6).length;
  final weekdayDays = now.day - weekendDays;
  return [
    if (ordered.isNotEmpty)
      'Your largest spending category is ${store.categories[ordered.first.key] ?? ordered.first.key}: ${Money.formatPaise(ordered.first.value)}.',
    if (previousFood > 0)
      'Food spending changed by ${((food - previousFood) * 100 / previousFood).toStringAsFixed(1)}% versus the full previous month.',
    'Average daily spending: ${Money.formatPaise(stats.monthlySpent ~/ now.day)}.',
    'Online food orders: $online this month.${online >= 5 ? ' Swiggy un family member aayiduchu pola!' : ''}',
    'Non-essential spending: ${Money.formatPaise(stats.monthlySpent - stats.essential)}.',
    'Regretted purchases: ${Money.formatPaise(stats.spent(stats.month.where((e) => e.regret == 'regretted')))}.',
    if ((category['tea'] ?? 0) > 0)
      'Tea and snacks: ${Money.formatPaise(category['tea']!)}. Tea kadaiya vaangidu da!',
    if (weekdayDays > 0 && weekendDays > 0)
      'Weekend daily average: ${Money.formatPaise(weekend ~/ weekendDays)}; weekday daily average: ${Money.formatPaise(weekday ~/ weekdayDays)}.${weekend / weekendDays > weekday / weekdayDays ? ' Weekend vandha wallet-ku leave illa da!' : ''}',
    'Estimated month-end spending: ${Money.formatPaise(projectedWithRecurring(store, stats))}. Includes known upcoming recurring payments once.',
    if (stats.projection > store.budgets.monthLimit(now)) 'Your current spending rate may exceed the monthly budget. Try the recommended daily limit.',
  ];
}

class InsightsPage extends StatelessWidget {
  const InsightsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    return PageBody(
      title: 'Spending insights',
      children: [
        if (store.stats().month.isEmpty)
          empty('Add transactions to build your personal insights.'),
        for (final s in spendingInsights(store))
          Card(
            child: ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: AppText(s),
            ),
          ),
        OutlinedButton(
          onPressed: () =>
              openPage(context, const AdvancedAnalyticsPage(analytics: true)),
          child: const AppText('Explore interactive analytics'),
        ),
      ],
    );
  }
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String period = 'Monthly';
  DateTime selected = indiaNow();
  (DateTime, DateTime) bounds() {
    final start = DateTime(selected.year, selected.month, selected.day);
    return switch (period) {
      'Daily' => (start, start.add(const Duration(days: 1))),
      'Weekly' => (
        start.subtract(Duration(days: start.weekday - 1)),
        start.add(Duration(days: 8 - start.weekday)),
      ),
      _ => (
        DateTime(selected.year, selected.month),
        DateTime(selected.year, selected.month + 1),
      ),
    };
  }

  String csvCell(Object? input) {
    var value = '$input';
    if (RegExp(r'^[=+@\-\t\r]').hasMatch(value)) value = "'$value";
    return '"${value.replaceAll('"', '""')}"';
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final stats = store.stats();
    final (start, end) = bounds();
    final rows = stats.period(start, end);
    final old = stats.period(
      period == 'Monthly'
          ? DateTime(start.year, start.month - 1)
          : start.subtract(end.difference(start)),
      start,
    );
    final income = rows
        .where((e) => e.type == 'income')
        .fold<int>(0, (s, e) => s + e.amount);
    final spending = stats.spent(rows);
    final essential = stats.spent(rows.where((e) => e.essential));
    final expenses = rows.where((e) => e.type == 'expense').toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    final merchants = <String, int>{};
    for (final e in expenses) {
      merchants.update(e.merchant, (v) => v + 1, ifAbsent: () => 1);
    }
    final frequent = merchants.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final budget = period == 'Monthly'
        ? store.budgets.monthLimit(start)
        : List.generate(
            end.difference(start).inDays,
            (i) => start.add(Duration(days: i)),
          ).fold<int>(0, (s, d) => s + store.budgets.dayLimit(d));
    final metrics = {
      'Total income': Money.formatPaise(income),
      'Total spending': Money.formatPaise(spending),
      'Net cash flow': Money.formatPaise(
        FinanceActions(store).cashFlow(start, end),
      ),
      'Essential spending': Money.formatPaise(essential),
      'Non-essential spending': Money.formatPaise(spending - essential),
      'Budget': Money.formatPaise(budget),
      'Remaining budget': Money.formatPaise(budget - spending),
      'Savings rate': income == 0
          ? 'No income recorded'
          : '${((income - spending) * 100 / income).toStringAsFixed(1)}%',
      'Largest expense': expenses.isEmpty
          ? 'None'
          : '${expenses.first.merchant} · ${Money.formatPaise(expenses.first.amount)}',
      'Most frequent merchant': frequent.isEmpty
          ? 'None'
          : '${frequent.first.key} · ${frequent.first.value} payments',
      'Previous period spending': Money.formatPaise(stats.spent(old)),
    };
    Future<void> export(bool pdf) async {
      if (pdf) {
        final doc = pw.Document();
        doc.addPage(
          pw.MultiPage(
            build: (_) => [
              pw.Header(
                level: 0,
                child: pw.Text('My Expense Tracker - $period Report'),
              ),
              pw.Text(
                '${dayKey(start)} to ${dayKey(end.subtract(const Duration(days: 1)))} | INR',
              ),
              pw.SizedBox(height: 16),
              for (final m in metrics.entries)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Text(
                    '${m.key}: ${m.value.replaceAll('₹', 'INR ')}',
                  ),
                ),
              pw.Header(level: 1, text: 'Category breakdown'),
              for (final c in stats.categories(rows).entries)
                pw.Text(
                  '${store.categories[c.key] ?? c.key}: INR ${moneyInput(c.value)}',
                ),
              pw.SizedBox(height: 16),
              pw.Text(
                'Savings rate is net cash flow / income. Actual goal contributions are tracked separately. Based only on recorded confirmed transactions.',
              ),
            ],
          ),
        );
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                await doc.save(),
                mimeType: 'application/pdf',
                name: 'selavu-report.pdf',
              ),
            ],
            fileNameOverrides: ['selavu-report.pdf'],
          ),
        );
      } else {
        final data = [
          [
            'ID',
            'Date',
            'Time',
            'Amount INR',
            'Type',
            'Category',
            'Merchant',
            'Method',
            'Account',
            'Reference',
            'Source',
            'Essential',
            'Tags',
          ],
          for (final e in rows)
            [
              e.id,
              dayKey(e.date),
              '${e.date.hour}:${e.date.minute}',
              moneyInput(e.amount),
              e.type,
              store.categories[e.category] ?? e.category,
              e.merchant,
              e.method,
              e.account,
              e.reference,
              e.source,
              e.essential,
              e.tags,
            ],
        ];
        final csv = data.map((row) => row.map(csvCell).join(',')).join('\r\n');
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                utf8.encode(csv),
                mimeType: 'text/csv',
                name: 'selavu-report.csv',
              ),
            ],
            fileNameOverrides: ['selavu-report.csv'],
          ),
        );
      }
    }

    return PageBody(
      title: 'Financial reports',
      actions: [
        IconButton(
          tooltip: 'Report date',
          onPressed: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: selected,
              firstDate: DateTime(2000),
              lastDate: indiaNow(),
            );
            if (d != null && mounted) setState(() => selected = d);
          },
          icon: const Icon(Icons.calendar_today),
        ),
      ],
      children: [
        SegmentedButton<String>(
          segments: [
            for (final p in ['Daily', 'Weekly', 'Monthly'])
              ButtonSegment(value: p, label: AppText(p)),
          ],
          selected: {period},
          onSelectionChanged: (v) => setState(() => period = v.first),
        ),
        const SizedBox(height: 12),
        AppText(
          '${dayKey(start)} — ${dayKey(end.subtract(const Duration(days: 1)))}',
        ),
        for (final m in metrics.entries)
          ListTile(title: AppText(m.key), trailing: AppText(m.value)),
        const Divider(),
        AppText(
          'Category breakdown',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final c in stats.categories(rows).entries)
          ListTile(
            title: AppText(store.categories[c.key] ?? c.key),
            trailing: AppText(Money.formatPaise(c.value)),
          ),
        const AppText(
          'Net cash flow includes actual payments, investments, loans and split settlements. Personal consumption includes only your share; internal transfers, pending approvals and deleted entries are excluded. Refunds reduce the linked purchase category.',
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => perform(context, () => export(true)),
              icon: const Icon(Icons.picture_as_pdf),
              label: const AppText('Export PDF'),
            ),
            OutlinedButton.icon(
              onPressed: () => perform(context, () => export(false)),
              icon: const Icon(Icons.table_view),
              label: const AppText('Export CSV'),
            ),
          ],
        ),
      ],
    );
  }
}
