import '../../../core/services/finance_tools.dart';
import 'planning_extensions.dart';
import 'financial_pages.dart';
import '../../reports/presentation/final_reports.dart';
import '../../../core/services/financial_foundation.dart';
import '../../../core/localization/strings.dart';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/models/models.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/common.dart';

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
        ListTile(
          title: const Text('Salary cycle and category budgets'),
          subtitle: const Text(
            'Calendar or salary-based periods; weekly category limits',
          ),
          leading: const Icon(Icons.calendar_month),
          onTap: () => openPage(context, const CyclePlanningPage()),
        ),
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
        'natureDefault': 'Default: essential / non-essential / unclassified',
      },
      initial: {
        'name': category?['name'] as String? ?? '',
        'icon': category?['icon'] as String? ?? 'category',
        'natureDefault':
            category?['natureDefault'] as String? ?? 'unclassified',
        'color': ((category?['color'] as int? ?? 0xff1b5e45) & 0xffffff)
            .toRadixString(16)
            .padLeft(6, '0'),
      },
    );
    if (r == null) return;
    if (r['name']!.isEmpty) throw const FormatException('Name is required');
    if (![
      'essential',
      'non-essential',
      'unclassified',
    ].contains(r['natureDefault'])) {
      throw const FormatException(
        'Use essential, non-essential or unclassified',
      );
    }
    final color = int.tryParse(r['color']!.replaceAll('#', ''), radix: 16);
    if (color == null) throw const FormatException('Use a hexadecimal color');
    final id = category?['id'] as String? ?? const Uuid().v4();
    await store.put('categories', id, {
      'name': r['name'],
      'icon': r['icon'],
      'color': 0xff000000 | color,
      'archived': category?['archived'] ?? false,
      'natureDefault': r['natureDefault'],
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
  @override
  Widget build(BuildContext context) => const SavingsPlanningPage();
}

class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key});
  @override
  Widget build(BuildContext context) => const ExtendedRecurringPage();
}

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});
  @override
  Widget build(BuildContext context) => const PurchaseToolsHub();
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
          'Recorded budget consistency',
          '${stats.discipline}/100',
          subtitle: 'Percentage of recorded spending days within budget. Blank dates are not treated as no-spend days.',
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
          store.budgets.monthLimit(store.budgets.cycle(stats.now).start),
          FinancialLedger(store).cycleSpent(stats.now),
          Icons.calendar_month_outlined,
        ),
        budgetCard(
          'Daily budget',
          'daily',
          store.budgets.dayLimit(stats.now),
          stats.todaySpent,
          Icons.wb_sunny_outlined,
        ),
        featureLink(
          context,
          'Smart Daily Budget',
          'Configured and adaptive limits',
          Icons.auto_graph,
          const SmartBudgetPage(),
        ),
        featureLink(
          context,
          'Savings goals',
          'Contributions, allocations and history',
          Icons.savings_outlined,
          const SavingsPlanningPage(),
        ),
        featureLink(
          context,
          'Spending pattern analysis',
          'Recorded comparisons and projections',
          Icons.insights,
          const FinancialInsightsPage(),
        ),
        featureLink(
          context,
          'Monthly Expense Wrapped',
          'Swipe through your recorded month',
          Icons.auto_awesome_outlined,
          const WrappedPage(),
        ),
        featureLink(
          context,
          'Should I Buy This?',
          'Compare a planned purchase',
          Icons.shopping_bag_outlined,
          const AffordabilityPage(),
        ),
        featureLink(
          context,
          'Recurring Expenses',
          'Subscriptions, essential bills & EMI',
          Icons.repeat,
          const RecurringPage(),
        ),
        featureLink(
          context,
          'Wishlist',
          'Purchase cooldowns & avoided spending',
          Icons.favorite_border,
          const WishlistPage(),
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
          'Recommended daily spending: ${Money.formatPaise(SmartBudget(store).recommended)}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
