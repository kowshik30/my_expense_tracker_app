import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/services/finance_tools.dart';
import '../../../core/utils/money.dart';
import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';
import '../../expenses/presentation/entry_form.dart';
import '../../transactions/presentation/transactions.dart';

class ExpenseCalendar extends StatefulWidget {
  const ExpenseCalendar({super.key});
  @override
  State<ExpenseCalendar> createState() => _ExpenseCalendarState();
}

class _ExpenseCalendarState extends State<ExpenseCalendar> {
  DateTime month = DateTime(indiaNow().year, indiaNow().month);
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final summary = CalendarSummary(store, month);
    final scheme = Theme.of(context).colorScheme;
    final padding = DateTime(month.year, month.month).weekday - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () =>
                  setState(() => month = DateTime(month.year, month.month - 1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                DateFormat.yMMMM().format(month),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () =>
                  setState(() => month = DateTime(month.year, month.month + 1)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Row(
          children: [
            for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(child: Center(child: Text(d))),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: padding + daysInMonth(month),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 72,
            crossAxisSpacing: 3,
            mainAxisSpacing: 5,
          ),
          itemBuilder: (context, i) {
            if (i < padding) return const SizedBox.shrink();
            final date = DateTime(month.year, month.month, i - padding + 1);
            final spent = summary.spent(date);
            final recorded = summary.on(date).any((e) => e.consumption);
            final limit = summary.limit(date);
            final color = !recorded
                ? scheme.outline
                : spent > limit
                ? scheme.error
                : spent * 100 >= limit * 75
                ? scheme.tertiary
                : scheme.primary;
            return Semantics(
              label:
                  '${dayKey(date)} ${recorded ? Money.formatPaise(spent) : 'No recorded expenses'}',
              button: true,
              child: InkWell(
                onTap: () => openPage(context, CalendarDayPage(date: date)),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                    border: sameDay(date, indiaNow())
                        ? Border.all(color: scheme.primary, width: 2)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${date.day}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        child: Text(
                          recorded ? Money.formatPaise(spent) : '—',
                          style: TextStyle(
                            fontSize: 10,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        const Text(
          'Grey: no record · Green: below 75% · Orange: 75–100% · Red: above limit',
        ),
        Metric(
          'Monthly spending',
          Money.formatPaise(
            summary.dates.fold<int>(0, (s, d) => s + summary.spent(d)),
          ),
        ),
        Text(
          '${summary.recorded} recorded spending days · ${summary.unrecorded} days without recorded expenses · ${summary.overspending} overspending days',
        ),
        Text(
          '${store.list('noSpend').where((r) => r['deleted'] != true && sameMonth(DateTime.parse(r['id'] as String), month)).length} explicitly marked no-spend days',
        ),
        if (summary.highest != null)
          Metric(
            'Highest spending day',
            '${summary.highest!.day} · ${Money.formatPaise(summary.spent(summary.highest!))}',
          ),
        Metric(
          'Longest recorded under-budget streak',
          '${summary.streak} days',
        ),
        Metric(
          'Average per elapsed calendar day',
          Money.formatPaise(summary.average),
        ),
        Metric('Recorded under-budget days', '${summary.underBudget} days'),
        Metric(
          'Longest confirmed no-spend streak',
          '${summary.noSpendStreak} days',
        ),
        const Text(
          'A blank day means no recorded expense, not proof of no spending. Historical daily limits are used when captured; otherwise the configured limit is shown.',
        ),
      ],
    );
  }
}

class CalendarDayPage extends StatelessWidget {
  const CalendarDayPage({super.key, required this.date});
  final DateTime date;
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final summary = CalendarSummary(store, DateTime(date.year, date.month));
    final rows = summary.on(date);
    final totals = store.stats().categories(rows);
    final key = dayKey(date);
    final marked =
        store.documents['noSpend']?[key]?['deleted'] != true &&
        store.documents['noSpend']?.containsKey(key) == true;
    return PageBody(
      title: DateFormat.yMMMd().format(date),
      children: [
        Metric('Recorded spending', Money.formatPaise(summary.spent(date))),
        Metric('Daily limit', Money.formatPaise(summary.limit(date))),
        FilledButton.icon(
          onPressed: date.isAfter(indiaNow())
              ? null
              : () => openPage(
                  context,
                  EntryForm(entry: Entry(amount: 0, date: date)),
                ),
          icon: const Icon(Icons.add),
          label: const Text('Add expense for this date'),
        ),
        if (!rows.any((e) => e.consumption) && !date.isAfter(indiaNow()))
          SwitchListTile(
            title: const Text('I confirm this was a no-spend day'),
            value: marked,
            onChanged: (v) =>
                store.put('noSpend', key, {'date': key, 'deleted': !v}),
          ),
        for (final c in totals.entries)
          ListTile(
            title: Text(store.categories[c.key] ?? c.key),
            trailing: Text(Money.formatPaise(c.value)),
          ),
        for (final e in rows)
          ListTile(
            title: Text(e.merchant.isEmpty ? e.type : e.merchant),
            subtitle: Text('${store.categories[e.category]} · ${e.type}'),
            trailing: Text(Money.formatPaise(e.amount)),
            onTap: () => openPage(context, EntryDetail(entry: e)),
          ),
        if (rows.isEmpty) empty('No transactions recorded for this date.'),
      ],
    );
  }
}
