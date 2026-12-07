import '../../calendar/presentation/expense_calendar.dart';
import '../../planning/presentation/planning_extensions.dart';
import '../../reports/presentation/final_reports.dart';
import '../../planning/presentation/financial_pages.dart';
import '../../../core/localization/strings.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../shared/models/models.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/category_spending_card.dart';
import '../../../shared/widgets/record_editor.dart';
import '../../expenses/presentation/entry_form.dart';

class DeletedTransactionsPage extends StatelessWidget {
  const DeletedTransactionsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final rows = store.entries
        .where(
          (e) =>
              e.deleted &&
              DateTime.now().toUtc().difference(e.updated).inDays <= 30,
        )
        .toList();
    return PageBody(
      title: 'Recently deleted',
      children: [
        const Text(
          'Restore records deleted within the last 30 days. Deletion markers remain available for synchronization.',
        ),
        if (rows.isEmpty) empty('No recently deleted transactions.'),
        for (final e in rows)
          ListTile(
            title: Text('${e.merchant} · ${Money.formatPaise(e.amount)}'),
            subtitle: Text(dayKey(e.date)),
            trailing: TextButton(
              onPressed: () =>
                  perform(context, () => store.save(e.copy()..deleted = false)),
              child: const Text('Restore'),
            ),
          ),
      ],
    );
  }
}

class BulkTransactionsPage extends StatefulWidget {
  const BulkTransactionsPage({super.key});
  @override
  State<BulkTransactionsPage> createState() => _BulkTransactionsPageState();
}

class _BulkTransactionsPageState extends State<BulkTransactionsPage> {
  final selected = <String>{};
  int count = 100;
  String query = '';
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final rows =
        store.entries
            .where(
              (e) =>
                  e.confirmed &&
                  '${e.merchant} ${e.category} ${e.description}'
                      .toLowerCase()
                      .contains(query.toLowerCase()),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final chosen = rows.where((e) => selected.contains(e.id)).toList();
    return PageBody(
      title: 'Bulk edit and export',
      children: [
        TextField(
          decoration: const InputDecoration(labelText: 'Search transactions'),
          onChanged: (v) => setState(() => query = v),
        ),
        Text('${chosen.length} selected'),
        Wrap(
          children: [
            TextButton(
              onPressed: () =>
                  setState(() => selected.addAll(rows.map((e) => e.id))),
              child: const Text('Select matching'),
            ),
            TextButton(
              onPressed: () => setState(selected.clear),
              child: const Text('Clear selection'),
            ),
            FilledButton(
              onPressed: chosen.isEmpty
                  ? null
                  : () => perform(context, () async {
                      final r = await editRecord(
                        context,
                        'Edit selected transactions',
                        [
                          RecordField(
                            'category',
                            'Category',
                            choices: {'': 'Keep existing', ...store.categories},
                          ),
                          const RecordField(
                            'nature',
                            'Spending classification',
                            choices: {
                              '': 'Keep existing',
                              'essential': 'Essential',
                              'non-essential': 'Non-essential',
                              'unclassified': 'Unclassified',
                            },
                          ),
                        ],
                      );
                      if (r == null) return;
                      await store.db.transaction(() async {
                        for (final e in chosen) {
                          final next = e.copy();
                          if (r['category'] != '') {
                            next.category = r['category'] as String;
                          }
                          if (r['nature'] != '') {
                            next.classification = r['nature'] as String;
                            next.essential = r['nature'] == 'essential';
                          }
                          await store.save(next);
                        }
                      });
                    }),
              child: const Text('Edit selected'),
            ),
            OutlinedButton(
              onPressed: chosen.isEmpty
                  ? null
                  : () => perform(context, () async {
                      if (!await confirm(
                        context,
                        'Export selected transactions?',
                        'The CSV includes recorded amounts and merchant names. Sharing requires your choice in the device share sheet.',
                      )) {
                        return;
                      }
                      String cell(Object? v) {
                        var text = '${v ?? ''}';
                        if (RegExp(r'^[=+@-]').hasMatch(text)) {
                          text = "'$text";
                        }
                        return '"${text.replaceAll('"', '""')}"';
                      }

                      final csv = [
                        [
                          'ID',
                          'Date',
                          'Type',
                          'Category',
                          'Merchant',
                          'Amount INR',
                          'Account masked',
                        ],
                        for (final e in chosen)
                          [
                            e.id,
                            dayKey(e.date),
                            e.type,
                            e.category,
                            e.merchant,
                            moneyInput(e.amount),
                            maskAccount(e.account),
                          ],
                      ].map((row) => row.map(cell).join(',')).join('\r\n');
                      await SharePlus.instance.share(
                        ShareParams(
                          files: [
                            XFile.fromData(
                              Uint8List.fromList(utf8.encode(csv)),
                              name: 'selected-transactions.csv',
                              mimeType: 'text/csv',
                            ),
                          ],
                          fileNameOverrides: ['selected-transactions.csv'],
                        ),
                      );
                    }),
              child: const Text('Export selected CSV'),
            ),
          ],
        ),
        for (final e in rows.take(count))
          CheckboxListTile(
            value: selected.contains(e.id),
            title: Text('${e.merchant} · ${Money.formatPaise(e.amount)}'),
            subtitle: Text(
              '${dayKey(e.date)} · ${store.categories[e.category] ?? e.category}',
            ),
            onChanged: (v) => setState(() {
              if (v == true) {
                selected.add(e.id);
              } else {
                selected.remove(e.id);
              }
            }),
          ),
        if (rows.length > count)
          TextButton(
            onPressed: () => setState(() => count += 100),
            child: const Text('Load more'),
          ),
      ],
    );
  }
}

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key, this.category, this.date, this.month});
  final String? category;
  final DateTime? date, month;
  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  String query = '', sort = 'Date';
  bool calendar = false;
  int visibleCount = 100;
  Map<String, String> filters = {};
  DateTimeRange? range;
  DateTime selectedMonth = indiaNow();
  @override
  void initState() {
    super.initState();
    if (widget.category != null) filters['category'] = widget.category!;
    if (widget.month != null) {
      final month = widget.month!;
      range = DateTimeRange(
        start: DateTime(month.year, month.month),
        end: DateTime(month.year, month.month + 1, 0),
      );
    }
    if (widget.date != null) {
      range = DateTimeRange(start: widget.date!, end: widget.date!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final now = indiaNow();
    final monthlyRows = store.entries.where(
      (e) =>
          e.consumption &&
          sameMonth(e.date, selectedMonth) &&
          (!sameMonth(selectedMonth, now) || !e.date.isAfter(now)),
    );
    final showMonthlyChart =
        widget.category == null && widget.date == null && widget.month == null;
    final viewSelector = SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('Transaction List')),
        ButtonSegment(value: true, label: Text('Calendar View')),
      ],
      selected: {calendar},
      onSelectionChanged: (v) => setState(() => calendar = v.first),
    );
    if (calendar && showMonthlyChart) {
      return PageBody(
        title: 'History',
        children: [
          viewSelector,
          featureLink(
            context,
            'Split Expenses',
            'Borrowed, lent & shared bills',
            Icons.call_split,
            const SplitExpensesPage(),
          ),
          const ExpenseCalendar(),
        ],
      );
    }
    final rows =
        store.entries
            .where((e) => e.confirmed)
            .where(
              (e) => '${e.merchant} ${e.description} ${e.tags} ${e.reference}'
                  .toLowerCase()
                  .contains(query.toLowerCase()),
            )
            .where((e) {
              // A donut drill-down shows only the consumption represented by its slices.
              if (widget.month != null &&
                  (!e.consumption ||
                      sameMonth(widget.month!, now) && e.date.isAfter(now))) {
                return false;
              }
              if (range != null &&
                  (e.date.isBefore(
                        DateTime(
                          range!.start.year,
                          range!.start.month,
                          range!.start.day,
                        ),
                      ) ||
                      !e.date.isBefore(
                        DateTime(
                          range!.end.year,
                          range!.end.month,
                          range!.end.day + 1,
                        ),
                      ))) {
                return false;
              }
              final fields = {
                'category': e.category,
                'merchant': e.merchant,
                'method': e.method,
                'account': e.account,
                'source': e.source,
                'tags': e.tags,
                'essential': e.essential ? 'yes' : 'no',
                'recurring': e.recurring ? 'yes' : 'no',
              };
              for (final f in fields.entries) {
                if ((filters[f.key] ?? '').isNotEmpty &&
                    !f.value.toLowerCase().contains(
                      filters[f.key]!.toLowerCase(),
                    )) {
                  return false;
                }
              }
              final min = num.tryParse(filters['min'] ?? '');
              final max = num.tryParse(filters['max'] ?? '');
              return (min == null || e.amount >= min * 100) &&
                  (max == null || e.amount <= max * 100);
            })
            .toList()
          ..sort(
            (a, b) => sort == 'Amount'
                ? b.amount.compareTo(a.amount)
                : sort == 'Category'
                ? a.category.compareTo(b.category)
                : b.date.compareTo(a.date),
          );
    return PageBody(
      title: 'History',
      actions: [
        IconButton(
          tooltip: 'Filter',
          icon: const Icon(Icons.filter_list),
          onPressed: () async {
            final result = await fieldsDialog(
              context,
              'Filters (leave blank for all)',
              {
                'category': 'Category ID',
                'merchant': 'Merchant contains',
                'min': 'Minimum ₹',
                'max': 'Maximum ₹',
                'method': 'Payment method',
                'account': 'Account last four',
                'source': 'Source: manual / sms / email',
                'tags': 'Tag contains',
                'essential': 'Essential: yes / no',
                'recurring': 'Recurring: yes / no',
              },
              initial: filters,
            );
            if (result != null && mounted) setState(() => filters = result);
          },
        ),
        IconButton(
          tooltip: 'Date range',
          icon: const Icon(Icons.date_range),
          onPressed: () async {
            final value = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              initialDateRange: range,
            );
            if (value != null && mounted) setState(() => range = value);
          },
        ),
      ],
      children: [
        if (showMonthlyChart) viewSelector,
        if (showMonthlyChart)
          ExpansionTile(
            title: const Text('Financial activity'),
            children: [
              ListTile(
                title: const Text('Income and cash flow'),
                onTap: () => openPage(context, const FinancialActivityPage()),
              ),
              ListTile(
                title: const Text('Refunds and cashback'),
                onTap: () => openPage(
                  context,
                  const FinancialActivityPage(mode: 'refunds'),
                ),
              ),
              ListTile(
                title: const Text('Investment transactions'),
                onTap: () => openPage(
                  context,
                  const FinancialActivityPage(mode: 'investments'),
                ),
              ),
              ListTile(
                title: const Text('Accounts and wallets'),
                onTap: () => openPage(context, const AccountsPage()),
              ),
              ListTile(
                title: const Text('Loans and money movements'),
                onTap: () => openPage(
                  context,
                  const FinancialActivityPage(mode: 'loans'),
                ),
              ),
              ListTile(
                title: const Text('Bulk edit and export'),
                onTap: () => openPage(context, const BulkTransactionsPage()),
              ),
              ListTile(
                title: const Text('Recently deleted'),
                onTap: () => openPage(context, const DeletedTransactionsPage()),
              ),
            ],
          ),
        if (showMonthlyChart)
          featureLink(
            context,
            'Split Expenses',
            'Borrowed, lent & shared bills',
            Icons.call_split,
            const SplitExpensesPage(),
          ),
        if (showMonthlyChart)
          CategorySpendingCard(
            key: const ValueKey('history-monthly-card'),
            title: 'Monthly spending',
            selector: TextButton(
              key: const ValueKey('history-month-selector'),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: () async {
                final month = await pickSpendingMonth(context, selectedMonth);
                if (month != null && mounted) {
                  setState(() => selectedMonth = month);
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    DateFormat('MMM yyyy').format(selectedMonth),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.expand_more, size: 14),
                ],
              ),
            ),
            totalPaise: monthlyRows.fold<int>(0, (sum, e) => sum + e.spending),
            totals: store.stats().categories(monthlyRows),
            categoryNames: store.categories,
            onCategorySelected: (category) => openPage(
              context,
              TransactionsPage(category: category, month: selectedMonth),
            ),
            chartKey: const ValueKey('history-monthly-donut'),
            totalKey: const ValueKey('history-monthly-total'),
            emptyMessage: 'No expenses recorded for this month.',
            semanticLabel: DateFormat.yMMMM().format(selectedMonth),
          ),
        Builder(
          builder: (context) {
            final pending = store.entries
                .where(
                  (e) => !e.deleted && ['pending', 'later'].contains(e.status),
                )
                .length;
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Card(
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  leading: Badge(
                    isLabelVisible: pending > 0,
                    child: const Icon(Icons.inbox_outlined),
                  ),
                  title: const Text('Pending approvals'),
                  subtitle: Text(
                    pending == 0
                        ? 'All caught up'
                        : '$pending transactions to review',
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => openPage(context, const ApprovalsPage()),
                ),
              ),
            );
          },
        ),
        TextField(
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: tr(
              context,
              'Search merchant, description, tag, reference',
            ),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        Row(
          children: [
            Expanded(
              child: DropdownButton<String>(
                value: sort,
                items: [
                  for (final s in ['Date', 'Amount', 'Category'])
                    DropdownMenuItem(value: s, child: AppText('Sort by $s')),
                ],
                onChanged: (v) => setState(() => sort = v!),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                filters = {};
                range = null;
              }),
              child: const AppText('Clear filters'),
            ),
          ],
        ),
        AppText(
          '${rows.length} transactions · ${Money.formatPaise(rows.fold(0, (s, e) => s + e.spending))} consumption',
        ),
        if (rows.isEmpty)
          empty(
            'No matching transactions. Add your first expense with the + button.',
          ),
        if (rows.length > visibleCount)
          TextButton(
            onPressed: () => setState(() => visibleCount += 100),
            child: Text('Load more (${rows.length - visibleCount} remaining)'),
          ),
        for (final e in rows.take(visibleCount))
          Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Icon(
                  e.type == 'income'
                      ? Icons.south_west
                      : e.type == 'transfer'
                      ? Icons.swap_horiz
                      : Icons.receipt_long,
                ),
              ),
              title: AppText(
                e.merchant.isEmpty
                    ? store.categories[e.category] ?? e.category
                    : e.merchant,
              ),
              subtitle: AppText(
                '${dayKey(e.date)} · ${store.categories[e.category] ?? e.category}\n${e.method} · ${e.type}${e.regret.isEmpty ? '' : ' · ${e.regret}'}',
              ),
              isThreeLine: true,
              trailing: AppText(
                Money.formatPaise(e.amount),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: e.type == 'income' || e.type == 'refund'
                      ? Theme.of(context).colorScheme.primary
                      : e.type == 'expense'
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
              onTap: () => openPage(context, EntryDetail(entry: e)),
            ),
          ),
      ],
    );
  }
}

class EntryDetail extends StatelessWidget {
  const EntryDetail({super.key, required this.entry});
  final Entry entry;
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final e = store.entries.where((e) => e.id == entry.id).firstOrNull ?? entry;
    return PageBody(
      title: 'Transaction details',
      children: [
        Metric(e.merchant, Money.formatPaise(e.amount)),
        for (final d in {
          'Type': e.type,
          'Category': store.categories[e.category] ?? e.category,
          'Subcategory': e.subcategory,
          'Description': e.description,
          'Date and time': '${e.date} (Asia/Kolkata)',
          'Payment': e.method,
          'Account': e.account,
          'Reference': e.reference,
          'Tags': e.tags,
          'Source': e.source,
          'Essential': e.essential ? 'Yes' : 'No',
          'Recurring': e.recurring ? 'Yes' : 'No',
          if (e.taxAmount != null) 'Tax': Money.formatPaise(e.taxAmount!),
          'Feeling': e.regret,
        }.entries)
          ListTile(
            title: AppText(d.key),
            subtitle: AppText(d.value.isEmpty ? '—' : d.value),
          ),
        if (e.receipt.isNotEmpty &&
            store.documents['receipts']?[e.receipt]?['data'] is String)
          Image.memory(
            base64Decode(
              store.documents['receipts']![e.receipt]!['data'] as String,
            ),
            height: 300,
            fit: BoxFit.contain,
          ),
        FilledButton(
          onPressed: () => openPage(context, EntryForm(entry: e)),
          child: const AppText('Edit'),
        ),
        OutlinedButton(
          onPressed: () =>
              openPage(context, EntryForm(entry: e, duplicate: true)),
          child: const AppText('Duplicate'),
        ),
        if (e.type == 'expense')
          OutlinedButton(
            onPressed: () => openPage(
              context,
              EntryForm(
                entry: Entry(
                  amount: e.amount,
                  type: 'refund',
                  linkedId: e.id,
                  merchant: e.merchant,
                  category: e.category,
                  essential: e.essential,
                ),
              ),
            ),
            child: const AppText('Record linked refund'),
          ),
        TextButton(
          onPressed: () => perform(context, () async {
            if (await confirm(
              context,
              'Delete transaction?',
              'This removes it from totals and queues its deletion for cloud sync.',
            )) {
              await store.deleteEntry(e);
              if (context.mounted) Navigator.pop(context);
            }
          }),
          child: AppText(
            'Delete transaction',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    );
  }
}

class ApprovalsPage extends StatefulWidget {
  const ApprovalsPage({super.key});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  final selected = <String>{};
  bool rejected = false;
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final rows = store.entries
        .where(
          (e) =>
              !e.deleted &&
              (rejected
                  ? e.status == 'rejected'
                  : ['pending', 'later'].contains(e.status)),
        )
        .toList();
    return PageBody(
      title: 'Pending approvals',
      actions: [
        IconButton(
          tooltip: 'Show rejected',
          onPressed: () => setState(() => rejected = !rejected),
          icon: Icon(rejected ? Icons.pending_actions : Icons.restore),
        ),
      ],
      children: [
        const AppText(
          'Detected transactions never affect spending until you approve them. Transfers and income remain separate from consumption.',
        ),
        if (!rejected)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () =>
                    setState(() => selected.addAll(rows.map((e) => e.id))),
                child: const AppText('Select all'),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => perform(context, () async {
                        for (final e in rows.where(
                          (e) => selected.contains(e.id),
                        )) {
                          if (e.possibleDuplicate.isEmpty) {
                            if (!context.mounted) return;
                            await openPage(context, EntryForm(entry: e));
                          }
                        }
                        setState(() => selected.clear());
                      }),
                child: const AppText('Review selected'),
              ),
              OutlinedButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => perform(context, () async {
                        for (final e in rows.where(
                          (e) => selected.contains(e.id),
                        )) {
                          await store.reject(e);
                        }
                        setState(() => selected.clear());
                      }),
                child: AppText('Reject selected'),
              ),
            ],
          ),
        if (rows.isEmpty)
          empty(
            rejected ? 'No rejected detections.' : 'All caught up. Detected SMS and email transactions will appear here.',
          ),
        for (final e in rows)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selected.contains(e.id),
                    onChanged: (v) => setState(
                      () => v == true
                          ? selected.add(e.id)
                          : selected.remove(e.id),
                    ),
                    title: AppText(
                      '${e.merchant} · ${Money.formatPaise(e.amount)}',
                    ),
                    subtitle: AppText(
                      'Choose category when adding · ${dayKey(e.date)}\n${e.source} · confidence ${e.confidence}% · ${e.type}',
                    ),
                  ),
                  if (e.possibleDuplicate.isNotEmpty)
                    AppText(
                      'Possible duplicate. Review both records before approving.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    children: rejected
                        ? [
                            TextButton(
                              onPressed: () => perform(
                                context,
                                () => store.save(e.copy()..status = 'pending'),
                              ),
                              child: const AppText('Restore'),
                            ),
                          ]
                        : [
                            TextButton(
                              onPressed: () =>
                                  openPage(context, EntryForm(entry: e)),
                              child: const AppText('Add'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  openPage(context, EntryForm(entry: e)),
                              child: const AppText('Edit & Log'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  perform(context, () => store.reject(e)),
                              child: const AppText('Reject'),
                            ),
                            TextButton(
                              onPressed: () => perform(
                                context,
                                () => store.save(e.copy()..status = 'later'),
                              ),
                              child: const AppText('Review Later'),
                            ),
                            if (e.possibleDuplicate.isNotEmpty)
                              TextButton(
                                onPressed: () => perform(context, () async {
                                  if (await confirm(
                                    context,
                                    'Confirm a separate transaction?',
                                    'Keep this detection as a different transaction from the possible duplicate?',
                                  )) {
                                    await store.save(
                                      e.copy()..possibleDuplicate = '',
                                    );
                                  }
                                }),
                                child: const AppText('Keep separate'),
                              ),
                            if (e.possibleDuplicate.isNotEmpty)
                              TextButton(
                                onPressed: () => perform(context, () async {
                                  final match = store.entries
                                      .where((r) => r.id == e.possibleDuplicate)
                                      .firstOrNull;
                                  if (match != null &&
                                      await confirm(
                                        context,
                                        'Merge duplicate?',
                                        'Keep the existing transaction and reject this duplicate detection?',
                                      )) {
                                    await store.reject(e);
                                  }
                                }),
                                child: const AppText('Merge with existing'),
                              ),
                          ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
