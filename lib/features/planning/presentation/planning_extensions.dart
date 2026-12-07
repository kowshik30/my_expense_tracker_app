import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/finance_tools.dart';
import '../../../core/notifications/roman_notifications.dart';
import '../../../core/utils/money.dart';
import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/record_editor.dart';
import '../../expenses/presentation/entry_form.dart';

Map<String, String> categories(BuildContext context) =>
    LedgerScope.of(context).store.categories;
Widget featureLink(
  BuildContext context,
  String title,
  String subtitle,
  IconData icon,
  Widget page,
) => Card(
  child: ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => openPage(context, page),
  ),
);

class SmartBudgetPage extends StatelessWidget {
  const SmartBudgetPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final budget = SmartBudget(store);
    return PageBody(
      title: 'Smart Daily Budget',
      children: [
        Metric('Configured daily limit', Money.formatPaise(budget.configured)),
        Metric(
          'Recommended daily limit',
          Money.formatPaise(budget.recommended),
        ),
        Metric(
          'Remaining active-cycle budget',
          Money.formatPaise(budget.remaining),
          subtitle:
              '${dayKey(budget.cycle.start)} to ${dayKey(budget.cycle.end.subtract(const Duration(days: 1)))}',
        ),
        Metric(
          'Reserved bills & recurring',
          Money.formatPaise(budget.reserved),
        ),
        Text(
          '${budget.days} days including today · ${Money.formatPaise(budget.available)} available after bills',
        ),
        if (budget.remaining <= 0)
          const Card(
            child: ListTile(
              leading: Icon(Icons.warning_amber),
              title: Text('Active-cycle budget exhausted'),
              subtitle: Text(
                'Daily allowance is ₹0. Review your plan before spending.',
              ),
            ),
          ),
        SwitchListTile(
          title: const Text('Adaptive daily budgeting'),
          subtitle: const Text(
            'Use the recommended amount for daily budget alerts. Your configured limit is kept separately.',
          ),
          value: store.settings['adaptiveBudget'] == true,
          onChanged: (v) => store.updateSettings({'adaptiveBudget': v}),
        ),
        const Text(
          'Recalculates from confirmed spending, unpaid essential bills and planned recurring payments. A scheduled payment is never counted as a paid expense.',
        ),
        featureLink(
          context,
          'Should I Buy This?',
          'Compare a purchase before spending',
          Icons.shopping_bag_outlined,
          const AffordabilityPage(),
        ),
      ],
    );
  }
}

class PurchaseToolsHub extends StatelessWidget {
  const PurchaseToolsHub({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Purchase tools',
    children: [
      featureLink(
        context,
        'Should I Buy This?',
        'See the before and after budget impact',
        Icons.calculate_outlined,
        const AffordabilityPage(),
      ),
      featureLink(
        context,
        'Wishlist & cooldown',
        'Pause before a planned purchase',
        Icons.favorite_border,
        const WishlistPage(),
      ),
    ],
  );
}

class AffordabilityPage extends StatefulWidget {
  const AffordabilityPage({super.key, this.initialPurchase});
  final Map<String, dynamic>? initialPurchase;
  @override
  State<AffordabilityPage> createState() => _AffordabilityPageState();
}

class _AffordabilityPageState extends State<AffordabilityPage> {
  Map<String, dynamic>? purchase;
  @override
  void initState() {
    super.initState();
    purchase = widget.initialPurchase;
  }

  Future<void> input() async {
    final result = await editRecord(context, 'Check a purchase', [
      const RecordField('name', 'Product name'),
      const RecordField('amount', 'Purchase amount ₹', kind: 'money'),
      RecordField('category', 'Category', choices: categories(context)),
      const RecordField('essential', 'Essential', kind: 'bool'),
      const RecordField(
        'description',
        'Description',
        kind: 'multiline',
        required: false,
      ),
    ], initial: purchase ?? {});
    if (result != null && mounted) setState(() => purchase = result);
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final budget = SmartBudget(store);
    final impact = purchase == null
        ? null
        : PurchaseImpact(budget, purchase!['amount'] as int);
    return PageBody(
      title: 'Should I Buy This?',
      children: [
        OutlinedButton.icon(
          onPressed: input,
          icon: const Icon(Icons.edit_outlined),
          label: Text(
            purchase == null
                ? 'Enter planned purchase'
                : 'Edit ${purchase!['name']}',
          ),
        ),
        if (impact == null)
          empty(
            'Check a purchase against your recorded budget before deciding.',
          )
        else ...[
          Card(
            child: ListTile(
              leading: Icon(
                Icons.circle,
                color: switch (impact.level) {
                  'green' => Theme.of(context).colorScheme.primary,
                  'orange' => Theme.of(context).colorScheme.tertiary,
                  _ => Theme.of(context).colorScheme.error,
                },
              ),
              title: Text(
                '${purchase!['name']} · ${Money.formatPaise(impact.amount)}',
              ),
              subtitle: Text(
                RomanNotifications.compose(
                  'purchase_${impact.level}',
                  store.settings,
                  values: {'amount': impact.amount},
                ).body,
              ),
            ),
          ),
          const Text(
            'Before → After',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Metric(
            'Remaining monthly budget',
            '${Money.formatPaise(impact.remaining)} → ${Money.formatPaise(impact.after)}',
          ),
          Metric(
            'Recommended daily allowance',
            '${Money.formatPaise(impact.beforeDaily)} → ${Money.formatPaise(impact.afterDaily)}',
          ),
          Metric(
            'Today’s spending',
            Money.formatPaise(budget.stats.todaySpent),
          ),
          Metric(
            'Remaining daily budget',
            Money.formatPaise(impact.dailyRemaining),
          ),
          Metric(
            'Monthly spending',
            Money.formatPaise(budget.stats.monthlySpent),
          ),
          Metric(
            'Remaining budget used',
            '${impact.percentage.toStringAsFixed(1)}%',
          ),
          Metric(
            'Upcoming essential bills',
            Money.formatPaise(budget.essentialReserved),
          ),
          Text(
            'All planned bills and renewals: ${Money.formatPaise(impact.reserved)}',
          ),
          Text(
            impact.after < impact.reserved
                ? 'This leaves insufficient room for recorded bills and renewals.'
                : 'Recorded essential bills remain covered within this budget.',
          ),
          const Text(
            'This compares recorded budgets and expenses only. Fitting the budget does not guarantee that a purchase is financially affordable.',
          ),
          FilledButton(
            onPressed: () => perform(context, () async {
              final saved = await openPage<bool>(
                context,
                EntryForm(
                  entry: Entry(
                    amount: impact.amount,
                    merchant: purchase!['name'] as String,
                    category: purchase!['category'] as String,
                    essential: purchase!['essential'] == true,
                    description: purchase!['description'] as String? ?? '',
                  ),
                ),
              );
              if (saved == true && mounted) {
                if (purchase?['id'] != null &&
                    store.documents['wishlist']?.containsKey(purchase!['id']) ==
                        true) {
                  await store.put('wishlist', purchase!['id'] as String, {
                    ...purchase!,
                    'status': 'purchased',
                  });
                }
                if (mounted) setState(() => purchase = null);
              }
            }),
            child: const Text('Add as Expense'),
          ),
          OutlinedButton(
            onPressed: () => perform(context, () async {
              await addWishlist(context, initial: purchase!);
            }),
            child: const Text('Save to Wishlist'),
          ),
          TextButton(
            onPressed: () => setState(() => purchase = null),
            child: const Text('Cancel Purchase'),
          ),
        ],
      ],
    );
  }
}

Future<void> addWishlist(
  BuildContext context, {
  Map<String, dynamic> initial = const {},
}) async {
  final store = LedgerScope.of(context).store;
  final result = await editRecord(
    context,
    'Planned purchase',
    [
      const RecordField('name', 'Product name'),
      const RecordField('amount', 'Price ₹', kind: 'money'),
      RecordField('category', 'Category', choices: store.categories),
      const RecordField('link', 'Product link', kind: 'url', required: false),
      const RecordField(
        'reason',
        'Why do you want it?',
        kind: 'multiline',
        required: false,
      ),
      const RecordField(
        'priority',
        'Priority',
        choices: {'low': 'Low', 'medium': 'Medium', 'high': 'High'},
      ),
      const RecordField(
        'hours',
        'Cooldown',
        choices: {
          '24': '24 hours',
          '48': '48 hours',
          '72': '72 hours',
          '168': '7 days',
          'custom': 'Custom',
        },
      ),
      const RecordField(
        'customHours',
        'Custom cooldown hours',
        kind: 'integer',
        required: false,
      ),
    ],
    initial: {'hours': '24', 'priority': 'medium', ...initial},
  );
  if (result == null) return;
  final hours = result['hours'] == 'custom'
      ? (result['customHours'] as int? ?? 24)
      : int.parse(result['hours'] as String);
  if (hours > 8760) {
    throw const FormatException('Choose a cooldown within one year');
  }
  final now = indiaNow();
  await store.put('wishlist', initial['id'] as String? ?? const Uuid().v4(), {
    ...initial,
    ...result,
    'status': 'active',
    'added': now.toIso8601String(),
    'due': now.add(Duration(hours: hours)).toIso8601String(),
  });
  if (context.mounted) {
    await LedgerScope.of(context).notifications.refreshReminders(store);
  }
}

class WishlistPage extends StatefulWidget {
  const WishlistPage({super.key});
  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final actions = FinanceActions(store);
    final items = store
        .list('wishlist')
        .where((r) => r['deleted'] != true)
        .toList();
    final avoided = store
        .list('avoided')
        .where((r) => r['deleted'] != true)
        .toList();
    final monthly = avoided
        .where(
          (r) => sameMonth(DateTime.parse(r['date'] as String), indiaNow()),
        )
        .fold<int>(0, (s, r) => s + (r['amount'] as int));
    final counts = <String, int>{};
    for (final r in items) {
      counts['${r['category']}'] = (counts['${r['category']}'] ?? 0) + 1;
    }
    final common = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return PageBody(
      title: 'Wishlist & cooldown',
      actions: [
        IconButton(
          tooltip: 'Add planned purchase',
          onPressed: () => perform(context, () => addWishlist(context)),
          icon: const Icon(Icons.add),
        ),
      ],
      children: [
        Metric(
          'Avoided spending',
          Money.formatPaise(
            avoided.fold<int>(0, (s, r) => s + (r['amount'] as int)),
          ),
        ),
        Text(
          '${items.where((r) => r['status'] == 'active').length} active · ${items.where((r) => r['status'] == 'purchased').length} purchased · ${avoided.length} skipped',
        ),
        Metric('Avoided this month', Money.formatPaise(monthly)),
        if (common.isNotEmpty)
          Text(
            'Most common impulse category: ${store.categories[common.first.key] ?? common.first.key}',
          ),
        const Text(
          'Avoided spending is a decision log, not actual savings or income.',
        ),
        for (final month
            in (avoided
                .map((r) => monthKey(DateTime.parse(r['date'] as String)))
                .toSet()
                .toList()
              ..sort()))
          Metric(
            month,
            Money.formatPaise(
              avoided
                  .where(
                    (r) =>
                        monthKey(DateTime.parse(r['date'] as String)) == month,
                  )
                  .fold<int>(0, (sum, r) => sum + (r['amount'] as int)),
            ),
          ),
        for (final r in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r['name']} · ${Money.formatPaise(r['amount'] as int)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${r['priority'] ?? 'medium'} priority · ${r['status']} · ${r['reason'] ?? ''}',
                  ),
                  if (r['link'] != null && '${r['link']}'.isNotEmpty)
                    SelectableText('${r['link']}'),
                  if (r['imageId'] != null &&
                      store.documents['receipts']?[r['imageId']]?['data']
                          is String)
                    Image.memory(
                      base64Decode(
                        store.documents['receipts']![r['imageId']]!['data']
                            as String,
                      ),
                      height: 100,
                    ),
                  if (r['status'] == 'active') ...[
                    Builder(
                      builder: (_) {
                        final left = DateTime.parse(r['due'] as String)
                            .difference(indiaNow());
                        return Text(
                          left.isNegative
                              ? 'Ready to review'
                              : '${left.inDays}d ${left.inHours % 24}h ${left.inMinutes % 60}m ${left.inSeconds % 60}s remaining',
                        );
                      },
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => openPage(
                            context,
                            AffordabilityPage(initialPurchase: r),
                          ),
                          child: const Text('Check budget'),
                        ),
                        TextButton(
                          onPressed: () => perform(context, () async {
                            await store.put('wishlist', r['id'] as String, {
                              ...r,
                              'reviewed': indiaNow().toIso8601String(),
                            });
                          }),
                          child: const Text('Still Want It'),
                        ),
                        TextButton(
                          onPressed: () => perform(context, () async {
                            final saved = await openPage<bool>(
                              context,
                              EntryForm(
                                entry: Entry(
                                  amount: r['amount'] as int,
                                  merchant: r['name'] as String,
                                  category: r['category'] as String? ?? 'other',
                                ),
                              ),
                            );
                            if (saved == true) {
                              await store.put('wishlist', r['id'] as String, {
                                ...r,
                                'status': 'purchased',
                              });
                              if (context.mounted) {
                                await LedgerScope.of(context).notifications
                                    .refreshReminders(store);
                              }
                            }
                          }),
                          child: const Text('Purchased'),
                        ),
                        TextButton(
                          onPressed: () => perform(context, () async {
                            await actions.skip(r);
                            if (context.mounted) {
                              await LedgerScope.of(context).notifications
                                  .refreshReminders(store);
                            }
                          }),
                          child: const Text('Skip Purchase'),
                        ),
                        TextButton(
                          onPressed: () => perform(
                            context,
                            () => addWishlist(context, initial: r),
                          ),
                          child: const Text('Extend Cooldown'),
                        ),
                        TextButton(
                          onPressed: () => perform(context, () async {
                            final image = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              maxWidth: 1200,
                            );
                            if (image == null) return;
                            final data = await image.readAsBytes();
                            if (data.length > 5 * 1024 * 1024) {
                              throw const FormatException(
                                'Choose an image under 5 MB',
                              );
                            }
                            final id = const Uuid().v4();
                            await store.put('receipts', id, {
                              'data': base64Encode(data),
                            }, queue: false);
                            await store.put('wishlist', r['id'] as String, {
                              ...r,
                              'imageId': id,
                            });
                          }),
                          child: const Text('Add image'),
                        ),
                      ],
                    ),
                  ],
                  TextButton(
                    onPressed: () =>
                        perform(context, () => actions.delete('wishlist', r)),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ),
          ),
        if (items.isEmpty)
          empty(
            'No planned purchases yet. Give your next non-essential purchase time.',
          ),
      ],
    );
  }
}

class SplitExpensesPage extends StatelessWidget {
  const SplitExpensesPage({super.key});
  Future<void> contact(BuildContext context) async {
    final store = LedgerScope.of(context).store;
    final r = await editRecord(context, 'New contact', [
      const RecordField('name', 'Name'),
      const RecordField('note', 'Note', required: false),
    ]);
    if (r != null) await store.put('contacts', const Uuid().v4(), r);
  }

  Future<void> loan(BuildContext context) async {
    final store = LedgerScope.of(context).store;
    final people = {
      for (final c in store.list('contacts').where((c) => c['deleted'] != true))
        c['id'] as String: c['name'] as String,
    };
    if (people.isEmpty) throw StateError('Add a contact first');
    final r = await editRecord(context, 'Borrowed / lent money', [
      RecordField('contact', 'Contact', choices: people),
      const RecordField('amount', 'Amount ₹', kind: 'money'),
      const RecordField(
        'dueDate',
        'Due date (optional)',
        kind: 'date',
        required: false,
      ),
      RecordField(
        'accountId',
        'Tracked account',
        choices: {
          '': 'Unassigned',
          for (final a
              in store.list('accounts').where((a) => a['deleted'] != true))
            a['id'] as String: '${a['name']}',
        },
      ),
      const RecordField(
        'kind',
        'Direction',
        choices: {'lent': 'I lent money', 'borrowed': 'I borrowed money'},
      ),
    ]);
    if (r != null) {
      await FinanceActions(store).loan(
        r['contact'] as String,
        r['amount'] as int,
        lent: r['kind'] == 'lent',
        dueDate: DateTime.tryParse('${r['dueDate']}'),
        accountId: r['accountId'] as String? ?? '',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final actions = FinanceActions(store);
    final balances = actions.balances;
    final people = {
      for (final c in store.list('contacts'))
        c['id'] as String: c['name'] as String,
    };
    return PageBody(
      title: 'Split Expenses',
      actions: [
        IconButton(
          tooltip: 'Add contact',
          onPressed: () => perform(context, () => contact(context)),
          icon: const Icon(Icons.person_add_alt),
        ),
      ],
      children: [
        Metric(
          'Others owe me',
          Money.formatPaise(
            balances.values.where((v) => v > 0).fold(0, (a, b) => a + b),
          ),
        ),
        Metric(
          'I owe others',
          Money.formatPaise(
            -balances.values.where((v) => v < 0).fold(0, (a, b) => a + b),
          ),
        ),
        Metric(
          'Total cash paid',
          Money.formatPaise(
            store
                .list('splits')
                .where((r) => r['deleted'] != true)
                .fold<int>(0, (s, r) => s + (r['cashPaid'] as int? ?? 0)),
          ),
        ),
        const Text(
          'Your personal share counts as spending. Loans and settlements are tracked separately and never added as another expense.',
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => openPage(context, const SplitEditorPage()),
              icon: const Icon(Icons.call_split),
              label: const Text('Split a bill'),
            ),
            OutlinedButton(
              onPressed: () => perform(context, () => loan(context)),
              child: const Text('Borrow / Lend'),
            ),
            TextButton(
              onPressed: () => perform(context, () => contact(context)),
              child: const Text('Add contact'),
            ),
          ],
        ),
        for (final c in people.entries)
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(c.value),
            subtitle: Text(
              (balances[c.key] ?? 0) >= 0 ? 'Owes you' : 'You owe',
            ),
            trailing: Text(Money.formatPaise((balances[c.key] ?? 0).abs())),
          ),
        for (final r in store.list('splits').where((r) => r['deleted'] != true))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r['name']} · ${Money.formatPaise(r['amount'] as int)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'Personal expense ${Money.formatPaise(r['personal'] as int? ?? 0)} · cash paid ${Money.formatPaise(r['cashPaid'] as int? ?? 0)}',
                  ),
                  if (r['dueDate'] != null) Text('Due date: ${r['dueDate']}'),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (r['entryId'] != null &&
                          !['lent', 'borrowed'].contains(r['kind']))
                        TextButton(
                          onPressed: () =>
                              openPage(context, SplitEditorPage(existing: r)),
                          child: const Text('Edit split'),
                        ),
                      TextButton(
                        onPressed: () => perform(context, () async {
                          if (await confirm(
                            context,
                            'Delete this split record?',
                            'Its linked expense and recorded settlements are removed from totals. No money is moved.',
                          )) {
                            await actions.deleteSplit(r);
                          }
                        }),
                        child: const Text('Delete record'),
                      ),
                    ],
                  ),
                  for (final c in (r['balances'] as Map).keys.cast<String>())
                    Builder(
                      builder: (_) {
                        final left = actions.outstanding(r, c);
                        return Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(people[c] ?? 'Contact'),
                              subtitle: Text(
                                left == 0
                                    ? 'Settled'
                                    : left > 0
                                    ? 'Owes you ${Money.formatPaise(left)}'
                                    : 'You owe ${Money.formatPaise(-left)}',
                              ),
                              trailing: left == 0
                                  ? const Icon(Icons.check_circle_outline)
                                  : TextButton(
                                      child: const Text('Settle'),
                                      onPressed: () => perform(
                                        context,
                                        () async {
                                          final result = await editRecord(
                                            context,
                                            'Record settlement',
                                            [
                                              const RecordField(
                                                'amount',
                                                'Amount ₹',
                                                kind: 'money',
                                              ),
                                              RecordField(
                                                'accountId',
                                                'Tracked account',
                                                choices: {
                                                  '': 'Unassigned',
                                                  for (final a
                                                      in store
                                                          .list('accounts')
                                                          .where(
                                                            (a) =>
                                                                a['deleted'] !=
                                                                true,
                                                          ))
                                                    a['id'] as String:
                                                        '${a['name']}',
                                                },
                                              ),
                                            ],
                                            initial: {'amount': left.abs()},
                                          );
                                          if (result != null) {
                                            await actions.settle(
                                              r,
                                              c,
                                              result['amount'] as int,
                                              accountId:
                                                  result['accountId']
                                                      as String? ??
                                                  '',
                                            );
                                          }
                                        },
                                      ),
                                    ),
                            ),
                            if (left > 0)
                              TextButton(
                                onPressed: () => perform(context, () async {
                                  final message = await editRecord(
                                    context,
                                    'Edit reminder before sharing',
                                    [
                                      const RecordField(
                                        'message',
                                        'Message',
                                        kind: 'multiline',
                                      ),
                                    ],
                                    initial: {
                                      'message': RomanNotifications.compose(
                                        'settlement',
                                        store.settings,
                                        values: {
                                          'contactName': people[c],
                                          'amount': left,
                                        },
                                      ).body,
                                    },
                                  );
                                  if (message != null) {
                                    await SharePlus.instance.share(
                                      ShareParams(
                                        text: message['message'] as String,
                                      ),
                                    );
                                  }
                                }),
                                child: const Text('Share reminder'),
                              ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        Text(
          'Settlement history',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final s
            in store.list('settlements').where((r) => r['deleted'] != true))
          ListTile(
            title: Text(
              '${people[s['contact']] ?? 'Contact'} · ${Money.formatPaise(s['amount'] as int)}',
            ),
            subtitle: Text('${s['direction']} · ${s['date']}'),
          ),
        if (store.list('splits').isEmpty)
          empty(
            'Add contacts manually, then split a bill or record borrowed/lent money.',
          ),
      ],
    );
  }
}

class SplitEditorPage extends StatefulWidget {
  const SplitEditorPage({super.key, this.existing});
  final Map<String, dynamic>? existing;
  @override
  State<SplitEditorPage> createState() => _SplitEditorPageState();
}

class _SplitEditorPageState extends State<SplitEditorPage> {
  final name = TextEditingController(), amount = TextEditingController();
  final weights = <String, TextEditingController>{};
  final selected = <String>{'me'};
  String mode = 'equal', payer = 'me', category = 'food';
  String? linked;
  String? error;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    if (r != null) {
      name.text = r['name'] as String;
      amount.text = moneyInput(r['amount'] as int);
      mode = 'custom';
      payer = r['payer'] as String;
      category = r['category'] as String? ?? 'food';
      linked = r['entryId'] as String?;
      selected
        ..clear()
        ..addAll(List<String>.from(r['participants'] as List));
      final shares = List<int>.from(r['shares'] as List);
      final ids = List<String>.from(r['participants'] as List);
      for (var i = 0; i < ids.length; i++) {
        weights[ids[i]] = TextEditingController(text: moneyInput(shares[i]));
      }
    }
  }

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    for (final c in weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final people = {
      'me': 'Me',
      for (final c in store.list('contacts').where((c) => c['deleted'] != true))
        c['id'] as String: c['name'] as String,
    };
    return PageBody(
      title: 'Split a bill',
      children: [
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Bill / merchant name'),
        ),
        TextField(
          controller: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Total bill ₹'),
        ),
        DropdownButtonFormField<String>(
          initialValue: linked,
          decoration: const InputDecoration(
            labelText: 'Link existing expense (optional)',
          ),
          isExpanded: true,
          items: [
            for (final e in store.entries.where(
              (e) =>
                  e.confirmed &&
                  e.type == 'expense' &&
                  !store
                      .list('splits')
                      .any(
                        (s) =>
                            s['entryId'] == e.id &&
                            s['id'] != widget.existing?['id'] &&
                            s['deleted'] != true,
                      ),
            ))
              DropdownMenuItem(
                value: e.id,
                child: Text(
                  '${e.merchant} · ${Money.formatPaise(e.amount)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() {
            linked = v;
            final e = store.entries.firstWhere((e) => e.id == v);
            amount.text = moneyInput(e.amount);
            name.text = e.merchant;
            category = e.category;
          }),
        ),
        DropdownButtonFormField<String>(
          initialValue: category,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            for (final c in store.categories.entries)
              DropdownMenuItem(value: c.key, child: Text(c.value)),
          ],
          onChanged: (v) => category = v!,
        ),
        const Text('Participants'),
        for (final c in people.entries)
          CheckboxListTile(
            title: Text(c.value),
            value: selected.contains(c.key),
            onChanged: c.key == 'me'
                ? null
                : (v) => setState(() {
                    v == true ? selected.add(c.key) : selected.remove(c.key);
                    if (!selected.contains(payer)) payer = 'me';
                  }),
          ),
        DropdownButtonFormField<String>(
          key: ValueKey(payer + selected.join()),
          initialValue: payer,
          decoration: const InputDecoration(
            labelText: 'Who paid the full bill?',
          ),
          items: [
            for (final id in selected)
              DropdownMenuItem(value: id, child: Text(people[id]!)),
          ],
          onChanged: (v) => payer = v!,
        ),
        DropdownButtonFormField<String>(
          initialValue: mode,
          decoration: const InputDecoration(labelText: 'Split method'),
          items: [
            for (final m in {
              'equal': 'Equal',
              'unequal': 'Unequal weights',
              'percentage': 'Percentage',
              'custom': 'Custom amounts',
            }.entries)
              DropdownMenuItem(value: m.key, child: Text(m.value)),
          ],
          onChanged: (v) => setState(() => mode = v!),
        ),
        if (mode != 'equal')
          for (final id in selected)
            TextField(
              controller: weights.putIfAbsent(
                id,
                () => TextEditingController(text: '1'),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText:
                    '${people[id]} · ${mode == 'percentage'
                        ? '%'
                        : mode == 'custom'
                        ? '₹'
                        : 'weight'}',
              ),
            ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(
          onPressed: saving
              ? null
              : () async {
                  setState(() {
                    saving = true;
                    error = null;
                  });
                  try {
                    if (name.text.trim().isEmpty || selected.length < 2) {
                      throw const FormatException(
                        'Enter a bill name and choose at least one contact',
                      );
                    }
                    final total = parseMoney(amount.text);
                    final ids = selected.toList();
                    final values = mode == 'equal'
                        ? List.filled(ids.length, 1)
                        : ids.map((id) {
                            final text = weights[id]!.text.trim();
                            if (text == '0' || text == '0.00') return 0;
                            return parseMoney(text);
                          }).toList();
                    if (mode == 'percentage' &&
                        values.fold<int>(0, (a, b) => a + b) != 10000) {
                      throw const FormatException(
                        'Percentages must add up to 100',
                      );
                    }
                    final shares = mode == 'custom'
                        ? values
                        : splitAmounts(total, values);
                    await FinanceActions(store).createSplit(
                      name: name.text.trim(),
                      total: total,
                      participants: ids,
                      shares: shares,
                      payer: payer,
                      category: category,
                      existingEntry: linked,
                      existingSplit: widget.existing?['id'] as String?,
                    );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    if (mounted) {
                      setState(
                        () => error = e is FormatException
                            ? e.message
                            : 'Could not create this split. Check the amounts.',
                      );
                    }
                  } finally {
                    if (mounted) setState(() => saving = false);
                  }
                },
          child: Text(saving ? 'Saving…' : 'Confirm split'),
        ),
      ],
    );
  }
}

class ExtendedRecurringPage extends StatelessWidget {
  const ExtendedRecurringPage({super.key});
  Future<void> edit(BuildContext context, Map<String, dynamic>? item) async {
    final store = LedgerScope.of(context).store;
    final now = indiaNow();
    final r = await editRecord(
      context,
      'Recurring payment',
      [
        const RecordField('name', 'Name'),
        RecordField('category', 'Category', choices: store.categories),
        const RecordField('amount', 'Amount ₹', kind: 'money'),
        const RecordField(
          'kind',
          'Payment kind',
          choices: {
            'subscription': 'Subscription',
            'recharge': 'Mobile recharge',
            'internet': 'Internet',
            'electricity': 'Electricity',
            'rent': 'Rent',
            'gym': 'Gym',
            'insurance': 'Insurance',
            'credit-card': 'Credit card repayment',
            'personal-emi': 'Personal loan EMI',
            'vehicle-emi': 'Vehicle loan EMI',
            'other': 'Other',
          },
        ),
        const RecordField(
          'frequency',
          'Frequency',
          choices: {
            'weekly': 'Weekly',
            'monthly': 'Monthly',
            'quarterly': 'Quarterly',
            'half-yearly': 'Half-yearly',
            'yearly': 'Yearly',
            'annual': 'Yearly (legacy)',
            'custom': 'Custom days',
          },
        ),
        const RecordField(
          'customDays',
          'Custom interval days',
          kind: 'integer',
          required: false,
        ),
        const RecordField('next', 'Next payment', kind: 'date'),
        const RecordField('start', 'Start date', kind: 'date'),
        const RecordField('end', 'End date', kind: 'date', required: false),
        RecordField(
          'method',
          'Payment method',
          choices: {for (final m in paymentMethods) m: m},
        ),
        const RecordField(
          'essential',
          'Reserve as an essential bill',
          kind: 'bool',
        ),
        const RecordField(
          'reminder',
          'Remind me',
          choices: {
            '7,3,1,0': 'All four reminders',
            '7': '7 days before',
            '3': '3 days before',
            '1': '1 day before',
            '0': 'On payment day',
            'off': 'No reminder',
          },
        ),
        const RecordField(
          'installments',
          'Total EMI installments (optional)',
          kind: 'integer',
          required: false,
        ),
      ],
      initial: {
        'next': dayKey(now),
        'start': item?['start'] ?? item?['next'] ?? dayKey(now),
        'frequency': 'monthly',
        'reminder': '1',
        'essential': true,
        ...?item,
      },
    );
    if (r == null) return;
    if (r['installments'] != null &&
        (r['installments'] as int) < (item?['paidInstallments'] as int? ?? 0)) {
      throw const FormatException(
        'Total installments cannot be below the paid count',
      );
    }
    if (DateTime.parse(r['next'] as String)
        .isBefore(DateTime.parse(r['start'] as String))) {
      throw const FormatException('Next payment must be on or after the start');
    }
    if (r['end'] != null &&
        DateTime.parse(r['end'] as String)
            .isBefore(DateTime.parse(r['next'] as String))) {
      throw const FormatException(
        'End date must be on or after the next payment',
      );
    }
    if (r['frequency'] == 'custom' && r['customDays'] == null) {
      throw const FormatException('Enter the custom interval');
    }
    await store.put('recurring', item?['id'] as String? ?? const Uuid().v4(), {
      ...?item,
      ...r,
      'anchorDay': DateTime.parse(r['next'] as String).day,
      'status': item?['status'] ?? 'active',
    });
    if (context.mounted) {
      await LedgerScope.of(context).notifications.refreshReminders(store);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final actions = FinanceActions(store);
    final now = indiaNow();
    final items =
        store.list('recurring').where((r) => r['deleted'] != true).toList()
          ..sort((a, b) => '${a['next']}'.compareTo('${b['next']}'));
    final annual = items
        .where((r) => r['status'] == 'active')
        .fold<int>(0, (s, r) => s + annualCost(r));
    final repeated = <String, List<Entry>>{};
    for (final e in store.entries.where(
      (e) => e.confirmed && e.type == 'expense' && e.merchant.isNotEmpty,
    )) {
      (repeated[e.merchant] ??= []).add(e);
    }
    return PageBody(
      title: 'Subscriptions & EMI',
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
        Text(
          '${items.where((r) => r['status'] == 'active').length} active subscriptions / bills',
        ),
        const Text(
          'Scheduled payments are reminders, not paid expenses. Card repayments stay separate from consumption.',
        ),
        for (final r in items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${r['name']} · ${Money.formatPaise(r['amount'] as int)}',
                    ),
                    subtitle: Text(
                      '${r['frequency']} · ${r['status']} · ${DateTime.parse(r['next'] as String).isBefore(DateTime(now.year, now.month, now.day)) ? 'Overdue' : 'Upcoming'} ${r['next']}',
                    ),
                    onTap: () => perform(context, () => edit(context, r)),
                  ),
                  if (r['installments'] != null)
                    Text(
                      '${((r['installments'] as int) - (r['paidInstallments'] as int? ?? 0)).clamp(0, 9999)} EMI installments remaining',
                    ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final status in [
                        'active',
                        'paused',
                        'completed',
                        'cancelled',
                      ])
                        ChoiceChip(
                          label: Text(status),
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
                      if (r['status'] == 'active')
                        TextButton(
                          onPressed: () => perform(context, () async {
                            final due = DateTime.parse(r['next'] as String);
                            final matching = store.entries
                                .where(
                                  (e) =>
                                      SmartBudget(store)
                                          .paymentMatches(r, e, due),
                                )
                                .toList();
                            if (matching.isNotEmpty) {
                              await actions.confirmRecurring(r, matching.first);
                            } else {
                              final candidate = Entry(
                                amount: r['amount'] as int,
                                merchant: r['name'] as String,
                                category: r['category'] as String? ?? 'other',
                                method: r['method'] as String? ?? 'UPI',
                                essential: r['essential'] == true,
                                recurring: true,
                                type: r['kind'] == 'credit-card'
                                    ? 'transfer'
                                    : 'expense',
                                tags: 'recurring:${r['id']}',
                              );
                              final saved = await openPage<bool>(
                                context,
                                EntryForm(entry: candidate),
                              );
                              if (saved != true) return;
                              await actions.confirmRecurring(
                                r,
                                store.entries.firstWhere(
                                  (e) => e.id == candidate.id,
                                ),
                              );
                            }
                            if (context.mounted) {
                              await LedgerScope.of(context).notifications
                                  .refreshReminders(store);
                            }
                          }),
                          child: const Text('Match / confirm payment'),
                        ),
                      TextButton(
                        onPressed: () => perform(
                          context,
                          () => actions.delete('recurring', r),
                        ),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (items.isEmpty)
          empty(
            'Add a bill, subscription or EMI. Nothing is recorded as paid until you confirm it.',
          ),
        Text(
          'Recurring cost by category',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final c in store.categories.entries.where(
          (c) => items.any(
            (r) => r['category'] == c.key && r['status'] == 'active',
          ),
        ))
          ListTile(
            title: Text(c.value),
            trailing: Text(
              Money.formatPaise(
                items
                        .where(
                          (r) =>
                              r['category'] == c.key && r['status'] == 'active',
                        )
                        .fold<int>(0, (s, r) => s + annualCost(r)) ~/
                    12,
              ),
            ),
          ),
        for (final s in repeated.entries.where(
          (s) => s.value.length >= 2 && !items.any((r) => r['name'] == s.key),
        ))
          Builder(
            builder: (_) {
              final rows = s.value..sort((a, b) => a.date.compareTo(b.date));
              final gap = rows.last.date
                  .difference(rows[rows.length - 2].date)
                  .inDays;
              if (gap < 5 || gap > 370) return const SizedBox.shrink();
              return ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: Text('Possible recurring: ${s.key}'),
                subtitle: Text(
                  'Recorded about $gap days apart · review before adding',
                ),
                onTap: () => perform(
                  context,
                  () => edit(context, {
                    'name': s.key,
                    'amount': rows.last.amount,
                    'frequency': gap <= 10
                        ? 'weekly'
                        : gap <= 40
                        ? 'monthly'
                        : gap <= 100
                        ? 'quarterly'
                        : 'yearly',
                    'next': dayKey(rows.last.date.add(Duration(days: gap))),
                    'start': dayKey(rows.first.date),
                    'category': rows.last.category,
                  }),
                ),
              );
            },
          ),
      ],
    );
  }
}
