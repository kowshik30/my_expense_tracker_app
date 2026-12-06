import '../../../core/localization/strings.dart';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/models/models.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/common.dart';
import '../../expenses/presentation/entry_form.dart';

class DetailedBudgetsPage extends StatelessWidget {
  const DetailedBudgetsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final b = store.budgets;
    final stats = store.stats();
    return PageBody(
      title: 'Budgets',
      children: [
        Metric(
          'Recommended daily spending',
          Money.formatPaise(stats.recommended),
          subtitle:
              'Remaining monthly budget ÷ remaining days including today.',
        ),
        for (final row in [
          ('daily', 'Daily limit', b.daily),
          ('monthly', 'Monthly limit', b.monthly),
          ('weekday', 'Weekday limit', b.weekday),
          ('weekend', 'Weekend limit', b.weekend),
        ])
          Card(
            child: ListTile(
              title: AppText(row.$2),
              trailing: AppText(Money.formatPaise(row.$3)),
              onTap: () => perform(context, () async {
                final result = await fieldsDialog(
                  context,
                  row.$2,
                  {'limit': 'Amount in ₹'},
                  initial: {'limit': moneyInput(row.$3)},
                );
                if (result == null) return;
                final value = parseMoney(result['limit']!);
                final updated = BudgetSettings.fromJson(b.toJson());
                switch (row.$1) {
                  case 'daily':
                    updated.daily = value;
                    updated.weekday = value;
                    updated.weekend = value;
                  case 'monthly':
                    updated.monthly = value;
                  case 'weekday':
                    updated.weekday = value;
                  case 'weekend':
                    updated.weekend = value;
                }
                await store.setBudgets(updated);
              }),
            ),
          ),
        ListTile(
          title: const AppText('Notification thresholds'),
          subtitle: AppText(
            '${b.thresholds.join(', ')}% · 101 means above budget',
          ),
          trailing: const Icon(Icons.edit),
          onTap: () => perform(context, () async {
            final result = await fieldsDialog(
              context,
              'Threshold percentages',
              {'values': 'Comma-separated percentages'},
              initial: {'values': b.thresholds.join(',')},
            );
            if (result == null) return;
            final values = result['values']!
                .split(',')
                .map((v) => int.tryParse(v.trim()))
                .toList();
            if (values.isEmpty ||
                values.any((v) => v == null || v <= 0 || v > 1000)) {
              throw const FormatException('Use percentages from 1 to 1000');
            }
            final updated = BudgetSettings.fromJson(b.toJson())
              ..thresholds = values.cast<int>().toSet().toList()
              ..thresholds.sort();
            await store.setBudgets(updated);
          }),
        ),
        const AppText(
          'Thresholds are remembered per India calendar day/month. Editing expenses cannot repeat an already delivered threshold in that period.',
        ),
        const SizedBox(height: 16),
        AppText(
          'Category monthly limits',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final c in store.categories.entries)
          ListTile(
            title: AppText(c.value),
            subtitle: AppText(
              'Spent ${Money.formatPaise(stats.categories(stats.month)[c.key] ?? 0)}',
            ),
            trailing: AppText(
              b.categories[c.key] == null
                  ? 'Set limit'
                  : Money.formatPaise(b.categories[c.key]!),
            ),
            onTap: () => perform(context, () async {
              final result = await fieldsDialog(
                context,
                c.value,
                {'limit': 'Monthly ₹ (blank removes limit)'},
                initial: {
                  'limit': b.categories[c.key] == null
                      ? ''
                      : moneyInput(b.categories[c.key]!),
                },
              );
              if (result == null) return;
              final updated = BudgetSettings.fromJson(b.toJson());
              if (result['limit']!.isEmpty) {
                updated.categories.remove(c.key);
              } else {
                updated.categories[c.key] = parseMoney(result['limit']!);
              }
              await store.setBudgets(updated);
            }),
          ),
        const SizedBox(height: 16),
        AppText(
          'Individual month overrides',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final m in b.months.entries)
          ListTile(
            title: AppText(m.key),
            trailing: AppText(Money.formatPaise(m.value)),
            onLongPress: () => perform(context, () async {
              final updated = BudgetSettings.fromJson(b.toJson())
                ..months.remove(m.key);
              await store.setBudgets(updated);
            }),
          ),
        OutlinedButton(
          onPressed: () => perform(context, () async {
            final r = await fieldsDialog(
              context,
              'Month budget',
              {'month': 'Month YYYY-MM', 'limit': 'Budget ₹'},
              initial: {'month': monthKey(indiaNow())},
            );
            if (r == null) return;
            if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(r['month']!)) {
              throw const FormatException('Use YYYY-MM');
            }
            final updated = BudgetSettings.fromJson(b.toJson());
            updated.months[r['month']!] = parseMoney(r['limit']!);
            await store.setBudgets(updated);
          }),
          child: const AppText('Add month override'),
        ),
      ],
    );
  }
}

class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});
  Future<void> edit(
    BuildContext context,
    Map<String, dynamic>? category,
  ) async {
    final store = LedgerScope.of(context).store;
    final r = await fieldsDialog(
      context,
      category == null ? 'New category' : 'Edit category',
      {
        'name': 'Category name',
        'icon': 'Icon: category / food / travel / home / health / shopping',
        'color': 'Hex color RRGGBB',
      },
      initial: {
        'name': category?['name'] as String? ?? '',
        'icon': category?['icon'] as String? ?? 'category',
        'color': ((category?['color'] as int? ?? 0xff1b5e45) & 0xffffff)
            .toRadixString(16)
            .padLeft(6, '0'),
      },
    );
    if (r == null) return;
    if (r['name']!.isEmpty) throw const FormatException('Name is required');
    final color = int.tryParse(r['color']!.replaceAll('#', ''), radix: 16);
    if (color == null) throw const FormatException('Use a hexadecimal color');
    final id = category?['id'] as String? ?? const Uuid().v4();
    await store.put('categories', id, {
      'name': r['name'],
      'icon': r['icon'],
      'color': 0xff000000 | color,
      'archived': category?['archived'] ?? false,
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    return PageBody(
      title: 'Categories',
      actions: [
        IconButton(
          tooltip: 'Add category',
          onPressed: () => perform(context, () => edit(context, null)),
          icon: const Icon(Icons.add),
        ),
      ],
      children: [
        for (final c in store.list('categories'))
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(c['color'] as int? ?? 0xff1b5e45),
                child: Icon(
                  categoryIcon(c['icon'] as String? ?? ''),
                  color: Colors.white,
                ),
              ),
              title: AppText('${c['name']}'),
              subtitle: AppText(c['archived'] == true ? 'Archived' : 'Active'),
              onTap: () => perform(context, () => edit(context, c)),
              trailing: IconButton(
                tooltip: c['archived'] == true ? 'Restore' : 'Archive',
                icon: Icon(
                  c['archived'] == true
                      ? Icons.unarchive
                      : Icons.archive_outlined,
                ),
                onPressed: () => perform(
                  context,
                  () => store.put('categories', c['id'] as String, {
                    ...c,
                    'archived': c['archived'] != true,
                  }),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

IconData categoryIcon(String name) => switch (name) {
  'food' || 'restaurant' => Icons.restaurant,
  'travel' || 'transport' => Icons.directions_bus,
  'home' => Icons.home,
  'health' => Icons.favorite,
  'shopping' => Icons.shopping_bag,
  _ => Icons.category,
};

class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key});
  Future<void> edit(BuildContext context, Map<String, dynamic>? goal) async {
    final store = LedgerScope.of(context).store;
    final r = await fieldsDialog(
      context,
      'Savings goal',
      {
        'name': 'Goal name',
        'target': 'Target ₹',
        'date': 'Target date YYYY-MM-DD',
      },
      initial: {
        'name': goal?['name'] as String? ?? '',
        'target': goal == null ? '' : moneyInput(goal['target'] as int),
        'date':
            goal?['date'] as String? ??
            dayKey(indiaNow().add(const Duration(days: 365))),
      },
    );
    if (r == null) return;
    if (r['name']!.isEmpty || DateTime.tryParse(r['date']!) == null) {
      throw const FormatException('Enter a name and valid target date');
    }
    await store.put('goals', goal?['id'] as String? ?? const Uuid().v4(), {
      ...?(goal),
      'name': r['name'],
      'target': parseMoney(r['target']!),
      'saved': goal?['saved'] ?? 0,
      'date': r['date'],
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    return PageBody(
      title: 'Savings goals',
      actions: [
        IconButton(
          tooltip: 'Add goal',
          onPressed: () => perform(context, () => edit(context, null)),
          icon: const Icon(Icons.add),
        ),
      ],
      children: [
        const AppText(
          'Contributions are actual savings you enter. Unused spending budget is not automatically added here.',
        ),
        if (store.list('goals').isEmpty)
          empty(
            'Build an emergency fund, plan a holiday, or save for a purchase.',
          ),
        for (final g in store.list('goals').where((g) => g['deleted'] != true))
          Builder(
            builder: (context) {
              final target = g['target'] as int;
              final saved = g['saved'] as int;
              final days = DateTime.parse(g['date'] as String)
                  .difference(indiaNow())
                  .inDays;
              final months = (days / 30).ceil().clamp(1, 1200);
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        '${g['name']}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 500),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: saved >= target
                              ? Colors.green.withValues(alpha: .2)
                              : null,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: AppText(
                          saved >= target
                              ? '🎉 Mass da! Goal achieve pannita!'
                              : '${Money.formatPaise(saved)} / ${Money.formatPaise(target)}',
                        ),
                      ),
                      LinearProgressIndicator(
                        value: (saved / target).clamp(0.0, 1.0),
                      ),
                      AppText(
                        '${(saved * 100 / target).clamp(0, 100).toStringAsFixed(1)}% · Remaining ${Money.formatPaise((target - saved).clamp(0, 1 << 53))}\nTarget ${g['date']} · Recommended ${Money.formatPaise(((target - saved).clamp(0, 1 << 53) / months).ceil())}/month',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: () => perform(context, () async {
                              final r = await fieldsDialog(
                                context,
                                'Record actual contribution',
                                {'amount': 'Contribution ₹'},
                              );
                              if (r == null) return;
                              final contribution = parseMoney(r['amount']!);
                              await store.put('goals', g['id'] as String, {
                                ...g,
                                'saved': saved + contribution,
                              });
                              await store.put(
                                'contributions',
                                const Uuid().v4(),
                                {
                                  'goal': g['id'],
                                  'amount': contribution,
                                  'date': indiaNow().toIso8601String(),
                                },
                              );
                              if (saved < target &&
                                  saved + contribution >= target &&
                                  context.mounted) {
                                await showDialog<void>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const AppText('🎉 Goal complete!'),
                                    content: const AppText(
                                      'Mass da! Selavu control panni goal achieve pannita!',
                                    ),
                                    actions: [
                                      FilledButton(
                                        onPressed: () => Navigator.pop(c),
                                        child: const AppText('Celebrate'),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            }),
                            child: const AppText('Contribute'),
                          ),
                          TextButton(
                            onPressed: () =>
                                perform(context, () => edit(context, g)),
                            child: const AppText('Edit'),
                          ),
                          TextButton(
                            onPressed: () => perform(context, () async {
                              if (await confirm(
                                context,
                                'Archive goal?',
                                'Keep its contribution history and archive this goal?',
                              )) {
                                await store.put('goals', g['id'] as String, {
                                  ...g,
                                  'deleted': true,
                                });
                              }
                            }),
                            child: const AppText('Archive'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key});
  Future<void> edit(BuildContext context, Map<String, dynamic>? item) async {
    final store = LedgerScope.of(context).store;
    final r = await fieldsDialog(
      context,
      'Recurring payment',
      {
        'name': 'Subscription / merchant',
        'amount': 'Amount ₹',
        'frequency': 'Frequency: monthly / annual / weekly',
        'next': 'Next payment YYYY-MM-DD',
      },
      initial: {
        'name': item?['name'] as String? ?? '',
        'amount': item == null ? '' : moneyInput(item['amount'] as int),
        'frequency': item?['frequency'] as String? ?? 'monthly',
        'next':
            item?['next'] as String? ??
            dayKey(indiaNow().add(const Duration(days: 30))),
      },
    );
    if (r == null) return;
    if (r['name']!.isEmpty ||
        !['monthly', 'annual', 'weekly'].contains(r['frequency']) ||
        DateTime.tryParse(r['next']!) == null) {
      throw const FormatException(
        'Enter a name, valid frequency, and YYYY-MM-DD date',
      );
    }
    await store.put('recurring', item?['id'] as String? ?? const Uuid().v4(), {
      ...?(item),
      'name': r['name'],
      'amount': parseMoney(r['amount']!),
      'frequency': r['frequency'],
      'next': r['next'],
      'status': item?['status'] ?? 'active',
    });
    if (context.mounted) {
      await LedgerScope.of(context).notifications.refreshReminders(store);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final items = store.list('recurring');
    final active = items.where((e) => e['status'] == 'active');
    final annual = active.fold<int>(
      0,
      (s, e) =>
          s +
          (e['amount'] as int) *
              (e['frequency'] == 'annual'
                  ? 1
                  : e['frequency'] == 'weekly'
                  ? 52
                  : 12),
    );
    final suggestions = <String, List<Entry>>{};
    for (final e in store.entries.where(
      (e) => e.confirmed && e.type == 'expense' && e.merchant.isNotEmpty,
    )) {
      (suggestions[e.merchant] ??= []).add(e);
    }
    return PageBody(
      title: 'Subscriptions & recurring',
      actions: [
        IconButton(
          tooltip: 'Add recurring payment',
          onPressed: () => perform(context, () => edit(context, null)),
          icon: const Icon(Icons.add),
        ),
      ],
      children: [
        Metric('Monthly recurring cost', Money.formatPaise(annual ~/ 12)),
        Metric('Annual recurring cost', Money.formatPaise(annual)),
        AppText(
          'Subscription mattum ${Money.formatPaise(annual ~/ 12)} pogudhu. Ellathayum use panriya?',
        ),
        const AppText(
          'Renewal reminders never create a paid expense automatically.',
        ),
        for (final r in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ListTile(
                    title: AppText(
                      '${r['name']} · ${Money.formatPaise(r['amount'] as int)}',
                    ),
                    subtitle: AppText(
                      '${r['frequency']} · ${r['status']} · next ${r['next']}',
                    ),
                    onTap: () => perform(context, () => edit(context, r)),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final status in ['active', 'paused', 'cancelled'])
                        ChoiceChip(
                          label: AppText(status),
                          selected: r['status'] == status,
                          onSelected: (_) => perform(context, () async {
                            await store.put('recurring', r['id'] as String, {
                              ...r,
                              'status': status,
                            });
                            if (context.mounted) {
                              await LedgerScope.of(context).notifications
                                  .refreshReminders(store);
                            }
                          }),
                        ),
                      TextButton(
                        onPressed: () => perform(context, () async {
                          final paid = await openPage<bool>(
                            context,
                            EntryForm(
                              entry: Entry(
                                amount: r['amount'] as int,
                                merchant: r['name'] as String,
                                category: store.suggest(r['name'] as String),
                                recurring: true,
                              ),
                            ),
                          );
                          if (paid != true) return;
                          final previous = DateTime.parse(r['next'] as String);
                          var next = previous;
                          do {
                            if (r['frequency'] == 'weekly') {
                              next = next.add(const Duration(days: 7));
                            } else {
                              final months = r['frequency'] == 'annual'
                                  ? 12
                                  : 1;
                              final first = DateTime(
                                next.year,
                                next.month + months,
                              );
                              final last = daysInMonth(first);
                              next = DateTime(
                                first.year,
                                first.month,
                                previous.day.clamp(1, last),
                              );
                            }
                          } while (!next.isAfter(indiaNow()));
                          await store.put('recurring', r['id'] as String, {
                            ...r,
                            'next': dayKey(next),
                          });
                          if (context.mounted) {
                            await LedgerScope.of(context).notifications
                                .refreshReminders(store);
                          }
                        }),
                        child: const AppText('Confirm payment'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (items.isEmpty)
          empty('Add a subscription or bill to get a reminder before renewal.'),
        for (final s in suggestions.entries.where(
          (e) => e.value.length >= 2 && !items.any((r) => r['name'] == e.key),
        ))
          ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: AppText('Possible recurring merchant: ${s.key}'),
            subtitle: const AppText(
              'Suggestion based on repeated recorded payments; review before adding.',
            ),
            onTap: () => perform(
              context,
              () => edit(context, {
                'name': s.key,
                'amount': s.value.last.amount,
                'frequency': 'monthly',
                'next': dayKey(indiaNow().add(const Duration(days: 30))),
                'status': 'active',
              }),
            ),
          ),
      ],
    );
  }
}

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final stats = store.stats();
    return PageBody(
      title: 'Purchase tools',
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.calculate_outlined),
            title: const AppText('Can I afford it?'),
            subtitle: const AppText(
              'See the effect on daily and monthly budgets.',
            ),
            onTap: () => perform(context, () async {
              final r = await fieldsDialog(context, 'Purchase affordability', {
                'amount': 'Proposed purchase ₹',
              });
              if (r == null) return;
              final amount = parseMoney(r['amount']!);
              if (!context.mounted) return;
              await showDialog<void>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const AppText('Budget impact'),
                  content: AppText(
                    'Daily remaining: ${Money.formatPaise(store.budgets.dayLimit(stats.now) - stats.todaySpent - amount)}\nMonthly remaining: ${Money.formatPaise(stats.remaining - amount)}\n${amount > stats.remaining ? 'This exceeds the remaining monthly budget.' : 'Consider your essential bills and savings commitments too.'}',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const AppText('Done'),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.hourglass_empty),
            title: const AppText('24-hour purchase cooldown'),
            subtitle: const AppText(
              'Give a non-essential purchase one day of thought.',
            ),
            onTap: () => perform(context, () async {
              final r = await fieldsDialog(context, 'Planned purchase', {
                'name': 'What would you like to buy?',
                'amount': 'Amount ₹',
              });
              if (r == null) return;
              if (r['name']!.isEmpty) {
                throw const FormatException('Enter the planned purchase');
              }
              await store.put('cooldowns', const Uuid().v4(), {
                'name': r['name'],
                'amount': parseMoney(r['amount']!),
                'due': indiaNow()
                    .add(const Duration(hours: 24))
                    .toIso8601String(),
                'status': 'waiting',
              });
              if (context.mounted) {
                await LedgerScope.of(context).notifications
                    .refreshReminders(store);
              }
            }),
          ),
        ),
        for (final c in store.list('cooldowns'))
          Card(
            child: ListTile(
              title: AppText(
                '${c['name']} · ${Money.formatPaise(c['amount'] as int)}',
              ),
              subtitle: AppText('Review after ${c['due']} · ${c['status']}'),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => perform(
                  context,
                  () => store.put('cooldowns', c['id'] as String, {
                    ...c,
                    'status': v,
                  }),
                ),
                itemBuilder: (_) => [
                  for (final s in ['waiting', 'skipped', 'purchased'])
                    PopupMenuItem(value: s, child: AppText(s)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class ChallengesPage extends StatelessWidget {
  const ChallengesPage({super.key});
  static const rules = {
    'food': 'No online food orders for 7 days',
    'shopping': 'No unnecessary shopping for 30 days',
    'budget': 'Stay within daily budget for 7 days',
    'essential': 'No non-essential spending today',
    'saving': 'Save a specified amount this month',
  };
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final stats = store.stats();
    return PageBody(
      title: 'Challenges & achievements',
      children: [
        Metric(
          'Financial discipline score',
          '${stats.discipline}/100',
          subtitle: 'Percentage of elapsed calendar days this month within that day’s budget. Days without recorded spending count as within budget.',
        ),
        Metric('Budget streak', '${stats.streak} completed days'),
        const AppText(
          'Records reflect only transactions you have recorded. Challenges are optional.',
        ),
        Wrap(
          spacing: 8,
          children: [
            if (stats.streak >= 7)
              const Chip(label: AppText('🏅 Seven-day budget streak')),
            if (store
                .list('goals')
                .any((g) => (g['saved'] as int) >= (g['target'] as int)))
              const Chip(label: AppText('🏆 Goal achiever')),
            if (stats.month.any((e) => e.type == 'expense') &&
                stats.monthlySpent <= store.budgets.monthLimit(stats.now))
              const Chip(label: AppText('🌱 Within monthly budget')),
          ],
        ),
        for (final r in rules.entries)
          ListTile(
            title: AppText(r.value),
            trailing: const Icon(Icons.add_circle_outline),
            onTap: () => perform(context, () async {
              var target = 0;
              if (r.key == 'saving') {
                final input = await fieldsDialog(context, 'Savings challenge', {
                  'amount': 'Target contributions ₹',
                });
                if (input == null) return;
                target = parseMoney(input['amount']!);
              }
              await store.put('challenges', const Uuid().v4(), {
                'type': r.key,
                'name': r.value,
                'start': dayKey(indiaNow()),
                'days': r.key == 'shopping'
                    ? 30
                    : r.key == 'essential'
                    ? 1
                    : r.key == 'saving'
                    ? daysInMonth(indiaNow()) - indiaNow().day + 1
                    : 7,
                'target': target,
              });
            }),
          ),
        for (final c in store.list('challenges'))
          Builder(
            builder: (context) {
              final start = DateTime.parse(c['start'] as String);
              final end = start.add(Duration(days: c['days'] as int));
              final rows = store.entries.where(
                (e) =>
                    e.confirmed &&
                    !e.date.isBefore(start) &&
                    e.date.isBefore(end),
              );
              bool failed = false;
              switch (c['type']) {
                case 'food':
                  failed = rows.any(
                    (e) =>
                        e.type == 'expense' &&
                        e.category == 'food' &&
                        RegExp(
                          'swiggy|zomato',
                          caseSensitive: false,
                        ).hasMatch(e.merchant),
                  );
                case 'shopping':
                  failed = rows.any(
                    (e) =>
                        e.type == 'expense' &&
                        e.category == 'shopping' &&
                        !e.essential,
                  );
                case 'essential':
                  failed = rows.any((e) => e.type == 'expense' && !e.essential);
                case 'budget':
                  for (
                    var d = start;
                    d.isBefore(end) && d.isBefore(indiaNow());
                    d = d.add(const Duration(days: 1))
                  ) {
                    if (stats.spent(rows.where((e) => sameDay(e.date, d))) >
                        store.budgets.dayLimit(d)) {
                      failed = true;
                    }
                  }
              }
              final contributions = store
                  .list('contributions')
                  .where((v) {
                    final date = DateTime.parse(v['date'] as String);
                    return !date.isBefore(start) && date.isBefore(end);
                  })
                  .fold<int>(0, (s, e) => s + (e['amount'] as int));
              final finished = !indiaNow().isBefore(end);
              final success =
                  !failed &&
                  (c['type'] != 'saving' ||
                      contributions >= (c['target'] as int));
              return Card(
                child: ListTile(
                  leading: Icon(
                    failed
                        ? Icons.close
                        : finished && success
                        ? Icons.emoji_events
                        : Icons.flag_outlined,
                  ),
                  title: AppText('${c['name']}'),
                  subtitle: AppText(
                    '${c['start']} → ${dayKey(end)}\n${failed
                        ? 'Challenge broken'
                        : finished
                        ? (success ? 'Completed! Mass da!' : 'Target not reached')
                        : 'In progress'}${c['type'] == 'saving' ? ' · ${Money.formatPaise(contributions)} contributed' : ''}',
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class BudgetsPage extends StatelessWidget {
  const BudgetsPage({super.key});
  Future<void> editLimit(BuildContext context, String key, int previous) async {
    final store = LedgerScope.of(context).store;
    final input = await fieldsDialog(
      context,
      key == 'monthly' ? 'Monthly budget' : 'Daily budget',
      {'limit': 'Amount in ₹'},
      initial: {'limit': moneyInput(previous)},
    );
    if (input == null) return;
    final next = BudgetSettings.fromJson(store.budgets.toJson());
    final value = parseMoney(input['limit']!);
    if (key == 'monthly') {
      next.monthly = value;
      if (next.months.containsKey(monthKey(indiaNow()))) {
        next.months[monthKey(indiaNow())] = value;
      }
    } else {
      next.daily = value;
      next.weekday = value;
      next.weekend = value;
    }
    await store.setBudgets(next);
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final stats = store.stats();
    final scheme = Theme.of(context).colorScheme;
    Widget budgetCard(
      String title,
      String key,
      int limit,
      int spent,
      IconData icon,
    ) => Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Edit $title',
                  onPressed: () =>
                      perform(context, () => editLimit(context, key, limit)),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              Money.formatPaise(limit),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 18),
            LinearProgressIndicator(
              value: limit <= 0 ? 0 : (spent / limit).clamp(0.0, 1.0),
              minHeight: 5,
              borderRadius: BorderRadius.circular(8),
              backgroundColor: scheme.outlineVariant,
              color: spent > limit ? scheme.error : scheme.primary,
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              runSpacing: 6,
              children: [
                Text(
                  '${Money.formatPaise(spent)} spent',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  '${Money.formatPaise(limit - spent)} left',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return PageBody(
      title: 'Budgets',
      children: [
        Text(
          'A little planning. More breathing room.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        budgetCard(
          'Monthly budget',
          'monthly',
          store.budgets.monthLimit(stats.now),
          stats.monthlySpent,
          Icons.calendar_month_outlined,
        ),
        budgetCard(
          'Daily budget',
          'daily',
          store.budgets.dayLimit(stats.now),
          stats.todaySpent,
          Icons.wb_sunny_outlined,
        ),
        const SizedBox(height: 6),
        Card(
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                leading: const Icon(Icons.category_outlined),
                title: const Text('Category budgets'),
                subtitle: Text(
                  '${store.budgets.categories.length} limits configured',
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => openPage(context, const DetailedBudgetsPage()),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                leading: const Icon(Icons.notifications_none_rounded),
                title: const Text('Budget alerts'),
                subtitle: Text(
                  store.budgets.thresholds
                      .map((v) => v == 101 ? 'Over budget' : '$v%')
                      .join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => openPage(context, const DetailedBudgetsPage()),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Advanced limits'),
                subtitle: const Text('Weekends & individual months'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => openPage(context, const DetailedBudgetsPage()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Recommended daily spending: ${Money.formatPaise(stats.recommended)}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
