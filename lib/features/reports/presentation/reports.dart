import '../../../core/services/finance_tools.dart';
import '../../../core/services/financial_foundation.dart';
import '../../../core/localization/strings.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../shared/models/models.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/common.dart';
import '../../dashboard/presentation/analytics_page.dart';

List<String> spendingInsights(dynamic store) =>
    SpendingAnalysis(store).insights();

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
  String category = '', account = '', type = '';
  bool hideAmounts = false;
  DateTimeRange? custom;
  DateTime selected = indiaNow();
  (DateTime, DateTime) bounds() {
    final start = DateTime(selected.year, selected.month, selected.day);
    return switch (period) {
      'Daily' => (start, start.add(const Duration(days: 1))),
      'Weekly' => (
        start.subtract(Duration(days: start.weekday - 1)),
        start.add(Duration(days: 8 - start.weekday)),
      ),
      'Annual' => (DateTime(selected.year), DateTime(selected.year + 1)),
      'Salary cycle' => (
        LedgerScope.of(context).store.budgets.cycle(selected).start,
        LedgerScope.of(context).store.budgets.cycle(selected).end,
      ),
      'Custom' => (
        custom?.start ?? DateTime(selected.year, selected.month),
        custom == null
            ? DateTime(selected.year, selected.month + 1)
            : DateTime(
                custom!.end.year,
                custom!.end.month,
                custom!.end.day + 1,
              ),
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
    bool matches(Entry e) =>
        (category.isEmpty || e.category == category) &&
        (account.isEmpty ||
            e.accountId == account ||
            e.toAccountId == account) &&
        (type.isEmpty || e.type == type);
    final rows = stats.period(start, end).where(matches).toList();
    final old = stats
        .period(
          period == 'Monthly'
              ? DateTime(start.year, start.month - 1)
              : start.subtract(end.difference(start)),
          start,
        )
        .where(matches)
        .toList();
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
    final budget = period == 'Annual'
        ? List.generate(
            12,
            (i) => DateTime(start.year, i + 1),
          ).fold<int>(0, (s, d) => s + store.budgets.monthLimit(d))
        : ['Monthly', 'Salary cycle'].contains(period)
        ? store.budgets.monthLimit(start)
        : List.generate(
            end.difference(start).inDays,
            (i) => start.add(Duration(days: i)),
          ).fold<int>(0, (s, d) => s + store.budgets.dayLimit(d));
    final metrics = {
      'Total income': Money.formatPaise(income),
      'Total spending': Money.formatPaise(spending),
      'Net cash flow (all transactions in period)': Money.formatPaise(
        FinanceActions(store).cashFlow(start, end),
      ),
      'Essential spending': Money.formatPaise(essential),
      'Non-essential spending': Money.formatPaise(
        stats.spent(rows.where((e) => e.nature == 'non-essential')),
      ),
      'Unclassified spending': Money.formatPaise(
        stats.spent(rows.where((e) => e.nature == 'unclassified')),
      ),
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
                    '${m.key}: ${hideAmounts ? 'Hidden' : m.value.replaceAll('₹', 'INR ')}',
                  ),
                ),
              pw.Header(level: 1, text: 'Category breakdown'),
              for (final c in stats.categories(rows).entries)
                pw.Text(
                  '${store.categories[c.key] ?? c.key}: ${hideAmounts ? 'Hidden' : 'INR ${moneyInput(c.value)}'}',
                ),
              pw.SizedBox(height: 16),
              pw.Text(
                'Savings rate is (income - personal consumption) / income. Actual goal contributions are tracked separately. Based only on recorded confirmed transactions.',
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
              hideAmounts ? 'Hidden' : moneyInput(e.amount),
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
        DropdownButtonFormField<String>(
          initialValue: period,
          decoration: const InputDecoration(labelText: 'Report period'),
          items: [
            for (final p in [
              'Daily',
              'Weekly',
              'Monthly',
              'Annual',
              'Salary cycle',
              'Custom',
            ])
              DropdownMenuItem(value: p, child: Text(p)),
          ],
          onChanged: (v) => setState(() => period = v!),
        ),
        if (period == 'Custom')
          TextButton(
            onPressed: () async {
              final range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                initialDateRange: custom,
              );
              if (range != null && mounted) setState(() => custom = range);
            },
            child: const Text('Choose custom dates'),
          ),
        DropdownButtonFormField<String>(
          initialValue: category,
          decoration: const InputDecoration(labelText: 'Category filter'),
          items: [
            const DropdownMenuItem(value: '', child: Text('All categories')),
            for (final c in store.categories.entries)
              DropdownMenuItem(value: c.key, child: Text(c.value)),
          ],
          onChanged: (v) => setState(() => category = v!),
        ),
        DropdownButtonFormField<String>(
          initialValue: account,
          decoration: const InputDecoration(labelText: 'Account filter'),
          items: [
            const DropdownMenuItem(value: '', child: Text('All accounts')),
            for (final a in FinancialLedger(store).accounts)
              DropdownMenuItem(
                value: a['id'] as String,
                child: Text('${a['name']}'),
              ),
          ],
          onChanged: (v) => setState(() => account = v!),
        ),
        DropdownButtonFormField<String>(
          initialValue: type,
          decoration: const InputDecoration(
            labelText: 'Transaction type filter',
          ),
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('All transaction types'),
            ),
            for (final t in transactionTypes.entries)
              DropdownMenuItem(value: t.key, child: Text(t.value)),
          ],
          onChanged: (v) => setState(() => type = v!),
        ),
        SwitchListTile(
          title: const Text('Hide amounts in reports and exports'),
          value: hideAmounts,
          onChanged: (v) => setState(() => hideAmounts = v),
        ),
        const SizedBox(height: 12),
        AppText(
          '${dayKey(start)} — ${dayKey(end.subtract(const Duration(days: 1)))}',
        ),
        for (final m in metrics.entries)
          ListTile(
            title: AppText(m.key),
            trailing: AppText(hideAmounts ? 'Hidden' : m.value),
          ),
        const Divider(),
        AppText(
          'Category breakdown',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final c in stats.categories(rows).entries)
          ListTile(
            title: AppText(store.categories[c.key] ?? c.key),
            trailing: AppText(
              hideAmounts ? 'Hidden' : Money.formatPaise(c.value),
            ),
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
