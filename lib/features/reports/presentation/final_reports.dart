import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/record_editor.dart';
import '../../../core/services/finance_tools.dart';
import '../../../core/utils/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../expenses/presentation/entry_form.dart';

class FinancialActivityPage extends StatelessWidget {
  const FinancialActivityPage({super.key, this.mode = 'income'});
  final String mode;
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store, now = indiaNow();
    final stats = store.stats(now),
        previous = store.stats(DateTime(now.year, now.month, 0, 23, 59));
    final types = switch (mode) {
      'refunds' => ['refund', 'cashback'],
      'investments' => ['investment', 'redemption'],
      'loans' => [
        'loan_disbursement',
        'loan_repayment',
        'borrowed',
        'lent',
        'settlement',
      ],
      _ => ['income'],
    };
    final title = switch (mode) {
      'refunds' => 'Refunds and cashback',
      'investments' => 'Investment contributions and redemptions',
      'loans' => 'Loans and money movements',
      _ => 'Income and cash flow',
    };
    return PageBody(
      title: title,
      actions: [
        IconButton(
          tooltip: 'Add transaction',
          icon: const Icon(Icons.add),
          onPressed: () => openPage(
            context,
            EntryForm(entry: Entry(amount: 0, type: types.first)),
          ),
        ),
      ],
      children: [
        if (mode == 'income') ...[
          Metric('Calendar-month income', Money.formatPaise(stats.income)),
          Metric(
            'Calendar-month consumption',
            Money.formatPaise(stats.monthlySpent),
          ),
          Metric(
            'Income minus expenses',
            Money.formatPaise(stats.income - stats.monthlySpent),
          ),
          Metric(
            'Savings rate',
            stats.income > 0
                ? '${stats.savingsRate.toStringAsFixed(1)}%'
                : 'Not available: no recorded income',
            subtitle: 'Income less consumption; this is not proof of savings contributions.',
          ),
          Metric(
            'Net recorded cash flow',
            Money.formatPaise(
              FinanceActions(store).cashFlow(
                DateTime(now.year, now.month),
                now.add(const Duration(seconds: 1)),
              ),
            ),
          ),
          Metric(
            'Previous full calendar month',
            'Income ${Money.formatPaise(previous.income)} · Expenses ${Money.formatPaise(previous.monthlySpent)}',
          ),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                minY: 0,
                barGroups: [
                  BarChartGroupData(
                    x: 0,
                    barRods: [
                      BarChartRodData(
                        toY: stats.income / 100,
                        color: AppTheme.colors(context).income,
                        width: 36,
                      ),
                    ],
                  ),
                  BarChartGroupData(
                    x: 1,
                    barRods: [
                      BarChartRodData(
                        toY: stats.monthlySpent.clamp(0, 1 << 53) / 100,
                        color: AppTheme.colors(context).expenses,
                        width: 36,
                      ),
                    ],
                  ),
                ],
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, meta) =>
                          Text(v == 0 ? 'Income' : 'Expenses'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (mode == 'refunds') ...[
          const Text(
            'Refunds reduce consumption on the credited date. Original purchase cost remains visible in History. Cashback is a separate credited benefit; discounts and reward points are not cash transactions.',
          ),
          OutlinedButton(
            onPressed: () => perform(context, () async {
              final expenses = {
                for (final e in store.entries.where(
                  (e) => e.confirmed && e.type == 'expense',
                ))
                  e.id: '${e.merchant} · ${Money.formatPaise(e.amount)}',
              };
              if (expenses.isEmpty) {
                throw StateError('Record the original expense first');
              }
              final r = await editRecord(
                context,
                'Expected refund',
                [
                  RecordField(
                    'linkedId',
                    'Original expense',
                    choices: expenses,
                  ),
                  const RecordField('name', 'Refund description'),
                  const RecordField('amount', 'Expected amount', kind: 'money'),
                  const RecordField('dueDate', 'Expected date', kind: 'date'),
                ],
                initial: {'dueDate': dayKey(now.add(const Duration(days: 7)))},
              );
              if (r != null) {
                await store.put('refundPlans', const Uuid().v4(), {
                  ...r,
                  'status': 'pending',
                });
              }
            }),
            child: const Text('Track an expected refund'),
          ),
          for (final plan
              in store.list('refundPlans').where((p) => p['deleted'] != true))
            ListTile(
              title: Text(
                '${plan['name']} · ${Money.formatPaise(plan['amount'] as int)}',
              ),
              subtitle: Text('${plan['status']} · Due ${plan['dueDate']}'),
              trailing: PopupMenuButton<String>(
                onSelected: (action) => perform(context, () async {
                  if (action == 'received') {
                    final entry = Entry(
                      amount: plan['amount'] as int,
                      type: 'refund',
                      linkedId: plan['linkedId'] as String,
                      description: '${plan['name']}',
                    );
                    final added = await openPage<bool>(
                      context,
                      EntryForm(entry: entry),
                    );
                    if (added == true) {
                      await store.put('refundPlans', plan['id'] as String, {
                        ...plan,
                        'status': 'received',
                        'entryId': entry.id,
                      });
                    }
                  } else {
                    await store.put('refundPlans', plan['id'] as String, {
                      ...plan,
                      'status': 'cancelled',
                    });
                  }
                }),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'received',
                    child: Text('Record received refund'),
                  ),
                  PopupMenuItem(
                    value: 'cancelled',
                    child: Text('Cancel expectation'),
                  ),
                ],
              ),
            ),
        ],
        if (mode == 'investments')
          const Text(
            'Contributions and redemptions are tracked separately from consumption and genuine income. No live investment prices are used.',
          ),
        for (final e
            in store.entries
                .where((e) => e.confirmed && types.contains(e.type))
                .toList()
              ..sort((a, b) => b.date.compareTo(a.date)))
          ListTile(
            title: Text(
              '${transactionTypes[e.type]} · ${Money.formatPaise(e.amount)}',
            ),
            subtitle: Text('${dayKey(e.date)} · ${e.merchant}'),
            onTap: () => openPage(context, EntryForm(entry: e)),
          ),
      ],
    );
  }
}

class WrappedPage extends StatefulWidget {
  const WrappedPage({super.key});
  @override
  State<WrappedPage> createState() => _WrappedPageState();
}

class _WrappedPageState extends State<WrappedPage> {
  DateTime month = DateTime(indiaNow().year, indiaNow().month);
  bool hidden = false;
  final boundary = GlobalKey();
  List<(String, String)> cards(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final end = DateTime(month.year, month.month + 1);
    final rows = store.entries
        .where(
          (e) => e.confirmed && !e.date.isBefore(month) && e.date.isBefore(end),
        )
        .toList();
    final expense = rows.fold(0, (s, e) => s + e.spending),
        income = rows
            .where((e) => e.type == 'income')
            .fold(0, (s, e) => s + e.amount);
    final categories = <String, int>{},
        merchants = <String, int>{},
        days = <String, int>{};
    for (final e in rows.where((e) => e.consumption)) {
      categories.update(
        e.category,
        (v) => v + e.spending,
        ifAbsent: () => e.spending,
      );
      days.update(
        dayKey(e.date),
        (v) => v + e.spending,
        ifAbsent: () => e.spending,
      );
      if (e.type == 'expense' && e.merchant.isNotEmpty) {
        merchants.update(e.merchant, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final top = categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final frequent = merchants.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final orderedDays = days.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final noSpend = store
        .list('noSpend')
        .where(
          (d) =>
              d['deleted'] != true &&
              '${d['id']}'.startsWith(monthKey(month)) &&
              !days.containsKey(d['id']),
        )
        .length;
    final skipped = store
        .list('avoided')
        .where(
          (d) =>
              d['deleted'] != true &&
              '${d['date'] ?? d['created']}'.startsWith(monthKey(month)),
        )
        .fold(0, (s, d) => s + (d['amount'] as int? ?? 0));
    final paid = store
        .list('recurringPayments')
        .where(
          (r) =>
              r['deleted'] != true &&
              '${r['date'] ?? r['created']}'.startsWith(monthKey(month)),
        )
        .fold(0, (s, r) => s + (r['amount'] as int? ?? 0));
    final under = days.entries
        .where(
          (d) =>
              d.value <=
              (store.documents['dailyBudgets']?[d.key]?['limit'] as int? ??
                  store.budgets.dayLimit(DateTime.parse(d.key))),
        )
        .length;
    final personality = top.isEmpty
        ? 'Getting started'
        : switch (top.first.key) {
            'food' => 'The Food Minister',
            'tea' => 'The Tea King',
            'shopping' => 'The Shopping Superstar',
            'subscriptions' => 'The Subscription Collector',
            _ =>
              under == days.length
                  ? 'The Budget Ninja'
                  : 'The Expense Explorer',
          };
    return [
      (
        'Monthly income and expenses',
        'Income ${Money.formatPaise(income)}\nConsumption ${Money.formatPaise(expense)}',
      ),
      (
        'Net income minus expenses',
        '${Money.formatPaise(income - expense)}\nSavings rate: ${income > 0 ? '${((income - expense) * 100 / income).toStringAsFixed(1)}%' : 'Unavailable without income'}\nThis is not a record of savings contributions.',
      ),
      (
        'Top spending categories',
        top.isEmpty
            ? 'No recorded consumption'
            : [
                for (final c in top.take(5))
                  '${store.categories[c.key] ?? c.key}: ${Money.formatPaise(c.value)}',
              ].join('\n'),
      ),
      (
        'Favourite merchants',
        frequent.isEmpty
            ? 'No recorded merchants'
            : [
                for (final m in frequent.take(5))
                  '${m.key}: ${m.value} purchases',
              ].join('\n'),
      ),
      (
        'Highest spending day',
        orderedDays.isEmpty
            ? 'No recorded spending'
            : '${orderedDays.first.key}: ${Money.formatPaise(orderedDays.first.value)}',
      ),
      (
        'Essential and non-essential',
        [
          for (final nature in ['essential', 'non-essential', 'unclassified'])
            '$nature: ${Money.formatPaise(rows.where((e) => e.nature == nature).fold(0, (s, e) => s + e.spending))}',
        ].join('\n'),
      ),
      (
        'Confirmed no-spend days',
        '$noSpend explicitly marked days. Dates without entries are not assumed to be no-spend days.',
      ),
      (
        'Subscription payments',
        'Confirmed matched recurring payments: ${Money.formatPaise(paid)}. Scheduled commitments are not treated as completed expenses.',
      ),
      (
        'Avoided wishlist purchases',
        'Estimated avoided spending: ${Money.formatPaise(skipped)}. This is not actual savings or income.',
      ),
      (
        'Savings goal progress',
        '${[for (final g in store.list('goals').where((g) => g['deleted'] != true)) '${g['name']}: ${Money.formatPaise(g['saved'] as int? ?? 0)} / ${Money.formatPaise(g['target'] as int)}'].join('\n')}\nGoal balances are current allocations, not historical month-end bank balances.',
      ),
      (
        'Budget achievements',
        '$under of ${days.length} recorded spending days stayed within the available daily limit. ${store.budgets.cycleStartDay == 1 ? 'Calendar-month consumption: ${Money.formatPaise(expense)}.' : 'Your salary cycle is separate from this calendar-month report.'}',
      ),
      (
        'Your recorded financial personality',
        '$personality\nRule: largest recorded category; Budget Ninja applies when all recorded spending days were under budget. A playful label, not a financial assessment.',
      ),
      (
        'Next month planning',
        top.isEmpty
            ? 'Record transactions to discover spending patterns.'
            : 'Review ${store.categories[top.first.key] ?? top.first.key}, your largest category. Reserve upcoming essential payments before planning discretionary purchases.',
      ),
    ];
  }

  Future<void> export(BuildContext context, bool png) async {
    final consent = await confirm(
      context,
      'Export report?',
      hidden ? 'All financial details will be hidden.' : 'This report includes recorded amounts and merchant names. Use Hide details first if needed.',
    );
    if (!consent || !context.mounted) return;
    final List<int> bytes;
    final String name, mime;
    if (png) {
      final render =
          boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (render == null) return;
      final image = await render.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      bytes = data!.buffer.asUint8List();
      name = 'expense-wrapped-${monthKey(month)}.png';
      mime = 'image/png';
    } else {
      final doc = pw.Document();
      for (final c in cards(context)) {
        doc.addPage(
          pw.Page(
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'My Expense Tracker - ${monthKey(month)}',
                  style: const pw.TextStyle(fontSize: 12),
                ),
                pw.SizedBox(height: 24),
                pw.Text(c.$1, style: const pw.TextStyle(fontSize: 22)),
                pw.SizedBox(height: 20),
                pw.Text(
                  hidden
                      ? 'Financial details hidden'
                      : c.$2.replaceAll('₹', 'INR '),
                ),
              ],
            ),
          ),
        );
      }
      bytes = await doc.save();
      name = 'expense-wrapped-${monthKey(month)}.pdf';
      mime = 'application/pdf';
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(Uint8List.fromList(bytes), name: name, mimeType: mime),
        ],
        fileNameOverrides: [name],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = cards(context), store = LedgerScope.of(context).store;
    final months = {
      monthKey(indiaNow()),
      ...store.entries.where((e) => e.confirmed).map((e) => monthKey(e.date)),
    }.toList()..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Expense Wrapped'),
        actions: [
          IconButton(
            tooltip: 'Export current card PNG',
            onPressed: () => perform(context, () => export(context, true)),
            icon: const Icon(Icons.image_outlined),
          ),
          IconButton(
            tooltip: 'Export all cards PDF',
            onPressed: () => perform(context, () => export(context, false)),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String>(
              initialValue: monthKey(month),
              decoration: const InputDecoration(labelText: 'Monthly archive'),
              items: [
                for (final m in months)
                  DropdownMenuItem(value: m, child: Text(m)),
              ],
              onChanged: (v) => setState(() => month = DateTime.parse('$v-01')),
            ),
          ),
          SwitchListTile(
            title: const Text('Hide financial details before sharing'),
            value: hidden,
            onChanged: (v) => setState(() => hidden = v),
          ),
          Expanded(
            child: RepaintBoundary(
              key: boundary,
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: PageView.builder(
                  key: ValueKey((month, hidden)),
                  itemCount: pages.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${index + 1} / ${pages.length} · ${monthKey(month)}',
                              ),
                              const SizedBox(height: 24),
                              Text(
                                pages[index].$1,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 24),
                              Text(
                                hidden
                                    ? 'Financial details hidden'
                                    : pages[index].$2,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Swipe to explore your recorded month.'),
          ),
        ],
      ),
    );
  }
}
