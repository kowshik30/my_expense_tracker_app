import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/financial_foundation.dart';
import '../../../core/services/finance_tools.dart';
import '../../dashboard/presentation/analytics_page.dart'
    show projectedWithRecurring;
import '../../../core/utils/money.dart';
import '../../../shared/models/models.dart';
import '../../../core/localization/strings.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/record_editor.dart';
import '../../expenses/presentation/entry_form.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});
  Future<void> edit(BuildContext context, Map<String, dynamic>? account) async {
    final store = LedgerScope.of(context).store;
    final value = await editRecord(
      context,
      'Tracked account',
      [
        const RecordField('name', 'Account name'),
        const RecordField('type', 'Account type', choices: accountTypes),
        const RecordField('provider', 'Bank or provider', required: false),
        const RecordField(
          'number',
          'Account number (last four digits only)',
          required: false,
        ),
        const RecordField(
          'openingBalance',
          'Opening balance in INR (negative for card debt)',
        ),
        const RecordField('openingDate', 'Opening balance date', kind: 'date'),
        const RecordField(
          'creditLimit',
          'Credit limit in INR (optional)',
          kind: 'money',
          required: false,
        ),
        const RecordField(
          'icon',
          'Icon',
          choices: {
            'bank': 'Bank',
            'wallet': 'Wallet',
            'cash': 'Cash',
            'card': 'Card',
          },
        ),
        const RecordField(
          'color',
          'Color',
          choices: {
            'blue': 'Blue',
            'mint': 'Mint',
            'amber': 'Amber',
            'pink': 'Pink',
          },
        ),
        const RecordField('archived', 'Archived', kind: 'bool'),
      ],
      initial: {
        ...?(account),
        'openingBalance': moneyInput(account?['openingBalance'] as int? ?? 0),
        'openingDate': account?['openingDate'] ?? dayKey(indiaNow()),
      },
    );
    if (value == null) return;
    final number = '${value['number'] ?? ''}';
    if (number.replaceAll(RegExp(r'\D'), '').length > 4) {
      throw const FormatException('Enter only the last four account digits');
    }
    await store.put(
      'accounts',
      account?['id'] as String? ?? const Uuid().v4(),
      {
        ...?(account),
        ...value,
        'number': maskAccount(number),
        'openingBalance': signedMoney('${value['openingBalance']}'),
        'currency': 'INR',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store,
        ledger = FinancialLedger(LedgerScope.of(context).store);
    return PageBody(
      title: 'Accounts and wallets',
      actions: [
        IconButton(
          onPressed: () => perform(context, () => edit(context, null)),
          icon: const Icon(Icons.add),
          tooltip: 'Add account',
        ),
      ],
      children: [
        const AppText(
          'Tracked balances are calculated from your opening balances and recorded transactions. They are not live bank balances.',
        ),
        Metric(
          'Combined cash and bank balance',
          Money.formatPaise(ledger.cashAndBank),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Transfer between accounts'),
          onPressed: () => perform(context, () async {
            final choices = {
              for (final a in ledger.accounts.where(
                (a) => a['archived'] != true,
              ))
                a['id'] as String: a['name'] as String,
            };
            if (choices.length < 2) {
              throw StateError('Add at least two accounts first');
            }
            final r = await editRecord(
              context,
              'Internal transfer',
              [
                RecordField('from', 'From account', choices: choices),
                RecordField('to', 'To account', choices: choices),
                const RecordField('amount', 'Amount', kind: 'money'),
                const RecordField('date', 'Date', kind: 'date'),
              ],
              initial: {'date': dayKey(indiaNow())},
            );
            if (r != null) {
              await ledger.transfer(
                r['from'] as String,
                r['to'] as String,
                r['amount'] as int,
                DateTime.parse(r['date'] as String),
              );
            }
          }),
        ),
        if (ledger.accounts.isEmpty)
          empty(
            'Add an opening balance, then select this account when recording transactions.',
          ),
        for (final account in ledger.accounts)
          Card(
            child: ExpansionTile(
              title: Text(
                '${account['name']}${account['archived'] == true ? ' (archived)' : ''}',
              ),
              subtitle: Text(
                '${accountTypes[account['type']]} · ${account['number'] ?? ''}\nTracked ${Money.formatPaise(ledger.balance(account['id'] as String))}',
              ),
              children: [
                if (account['type'] == 'credit')
                  ListTile(
                    title: const Text('Card outstanding / available credit'),
                    subtitle: Text(
                      '${Money.formatPaise((-ledger.balance(account['id'] as String)).clamp(0, 1 << 53))} / ${Money.formatPaise((account['creditLimit'] as int? ?? 0) + ledger.balance(account['id'] as String))}',
                    ),
                  ),
                TextButton(
                  onPressed: () =>
                      perform(context, () => edit(context, account)),
                  child: const Text('Edit account'),
                ),
                TextButton(
                  onPressed: () => perform(context, () async {
                    final r = await fieldsDialog(
                      context,
                      'Reconcile tracked balance',
                      {'balance': 'Observed balance in INR (may be negative)'},
                    );
                    if (r != null) {
                      await ledger.reconcile(
                        account['id'] as String,
                        signedMoney(r['balance']!),
                        indiaNow(),
                      );
                    }
                  }),
                  child: const Text('Reconcile balance'),
                ),
                for (final e
                    in store.entries
                        .where(
                          (e) =>
                              e.confirmed &&
                              (e.accountId == account['id'] ||
                                  e.toAccountId == account['id']),
                        )
                        .take(30))
                  ListTile(
                    title: Text(
                      e.merchant.isEmpty
                          ? transactionTypes[e.type] ?? e.type
                          : e.merchant,
                    ),
                    subtitle: Text(
                      '${dayKey(e.date)} · ${Money.formatPaise(e.amount)}',
                    ),
                    onTap: () => openPage(context, EntryForm(entry: e)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class CyclePlanningPage extends StatelessWidget {
  const CyclePlanningPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store, b = store.budgets;
    final cycle = b.cycle(indiaNow());
    Future<void> save(BudgetSettings next) => store.setBudgets(next);
    return PageBody(
      title: 'Budget cycle and category limits',
      children: [
        Metric(
          'Active budget cycle',
          '${dayKey(cycle.start)} to ${dayKey(cycle.end.subtract(const Duration(days: 1)))}',
          subtitle: 'Home charts and calendar reports continue to use calendar months.',
        ),
        ListTile(
          title: const Text('Monthly cycle starts on'),
          subtitle: Text(
            b.cycleStartDay == 1
                ? 'Calendar month'
                : 'Day ${b.cycleStartDay}; shorter months use the last valid day',
          ),
          trailing: const Icon(Icons.edit_calendar),
          onTap: () => perform(context, () async {
            final r = await fieldsDialog(
              context,
              'Budget cycle',
              {'day': 'Starting day (1–31)'},
              initial: {'day': '${b.cycleStartDay}'},
            );
            if (r == null) return;
            final day = int.tryParse(r['day']!);
            if (day == null || day < 1 || day > 31) {
              throw const FormatException('Choose a day from 1 to 31');
            }
            await save(
              BudgetSettings.fromJson(b.toJson())..cycleStartDay = day,
            );
          }),
        ),
        SwitchListTile(
          title: const Text(
            'Include investment contributions in cash-outflow budgets',
          ),
          subtitle: const Text(
            'Consumption charts continue to exclude investments.',
          ),
          value: b.includeInvestments,
          onChanged: (v) => perform(
            context,
            () => save(
              BudgetSettings.fromJson(b.toJson())..includeInvestments = v,
            ),
          ),
        ),
        for (final c in store.categories.entries)
          ListTile(
            title: Text(c.value),
            subtitle: Text(
              'Weekly ${Money.formatPaise(FinancialLedger(store).categorySpent(c.key, indiaNow(), weekly: true))} / ${b.weeklyCategories[c.key] == null ? 'Not set' : Money.formatPaise(b.weeklyCategories[c.key]!)}',
            ),
            onTap: () => perform(context, () async {
              final r = await fieldsDialog(
                context,
                '${c.value} budgets',
                {
                  'weekly': 'Weekly limit INR (blank removes)',
                  'monthly': 'Cycle limit INR (blank removes)',
                },
                initial: {
                  'weekly': b.weeklyCategories[c.key] == null
                      ? ''
                      : moneyInput(b.weeklyCategories[c.key]!),
                  'monthly': b.categories[c.key] == null
                      ? ''
                      : moneyInput(b.categories[c.key]!),
                },
              );
              if (r == null) return;
              final next = BudgetSettings.fromJson(b.toJson());
              for (final p in [
                ('weekly', next.weeklyCategories),
                ('monthly', next.categories),
              ]) {
                if (r[p.$1]!.isEmpty) {
                  p.$2.remove(c.key);
                } else {
                  p.$2[c.key] = parseMoney(r[p.$1]!);
                }
              }
              await save(next);
            }),
          ),
      ],
    );
  }
}

class SavingsPlanningPage extends StatelessWidget {
  const SavingsPlanningPage({super.key});
  Future<void> edit(BuildContext context, Map<String, dynamic>? goal) async {
    final store = LedgerScope.of(context).store;
    final r = await editRecord(
      context,
      'Savings goal',
      [
        const RecordField('name', 'Goal name'),
        const RecordField('target', 'Target amount', kind: 'money'),
        const RecordField('date', 'Target date', kind: 'date'),
        const RecordField(
          'priority',
          'Priority',
          choices: {'low': 'Low', 'medium': 'Medium', 'high': 'High'},
        ),
        RecordField(
          'accountId',
          'Linked account',
          choices: {
            '': 'No linked account',
            for (final a in FinancialLedger(store).accounts)
              a['id'] as String: a['name'] as String,
          },
        ),
        const RecordField(
          'status',
          'Status',
          choices: {
            'active': 'Active',
            'paused': 'Paused',
            'cancelled': 'Cancelled',
            'completed': 'Completed',
          },
        ),
        const RecordField('reminder', 'Enable reminder', kind: 'bool'),
      ],
      initial: {
        ...?(goal),
        'date':
            goal?['date'] ?? dayKey(indiaNow().add(const Duration(days: 365))),
      },
    );
    if (r != null) {
      await store.put('goals', goal?['id'] as String? ?? const Uuid().v4(), {
        ...?(goal),
        ...r,
        'saved': goal?['saved'] ?? 0,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final finance = FinancialLedger(store);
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
          'Goal allocations do not create income or spending. Link an actual savings transfer to distinguish it from a virtual allocation. Unused budgets and skipped purchases are not savings contributions.',
        ),
        for (final goal
            in store.list('goals').where((g) => g['deleted'] != true))
          Builder(
            builder: (context) {
              final progress = finance.goalProgress(goal),
                  saved = goal['saved'] as int? ?? 0,
                  target = goal['target'] as int;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${goal['name']} · ${goal['status'] ?? 'active'}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (goal['imageId'] != null)
                        Builder(
                          builder: (context) {
                            try {
                              final image = store
                                  .documents['receipts']?[goal['imageId']]?['data'];
                              return image is String
                                  ? Image.memory(
                                      base64Decode(image),
                                      height: 120,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) =>
                                          const Text('Image unavailable'),
                                    )
                                  : const Text(
                                      'Image is private to its original device',
                                    );
                            } catch (_) {
                              return const Text('Image unavailable');
                            }
                          },
                        ),
                      LinearProgressIndicator(
                        value: (saved / target).clamp(0.0, 1.0),
                      ),
                      Text(
                        '${Money.formatPaise(saved)} / ${Money.formatPaise(target)} · ${(saved * 100 / target).toStringAsFixed(1)}%',
                      ),
                      Text(
                        'Remaining ${Money.formatPaise(progress['remaining'] as int)}\nRequired per week ${Money.formatPaise(progress['weekly'] as int)}; per month ${Money.formatPaise(progress['monthly'] as int)}\nEstimated completion: ${progress['estimatedCompletion'] ?? 'More contribution history needed'}',
                      ),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () => perform(context, () async {
                              final photo = await ImagePicker().pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 1200,
                                imageQuality: 75,
                              );
                              if (photo == null) return;
                              final bytes = await photo.readAsBytes();
                              if (bytes.length > 5 * 1024 * 1024) {
                                throw const FormatException(
                                  'Choose an image smaller than 5 MB',
                                );
                              }
                              final id = const Uuid().v4();
                              await store.put('receipts', id, {
                                'data': base64Encode(bytes),
                              }, queue: false);
                              await store.put('goals', goal['id'] as String, {
                                ...goal,
                                'imageId': id,
                              });
                            }),
                            child: Text(
                              goal['imageId'] == null
                                  ? 'Attach private image'
                                  : 'Change image',
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                perform(context, () => edit(context, goal)),
                            child: const Text('Edit'),
                          ),
                          for (final withdraw in [false, true])
                            TextButton(
                              onPressed: () => perform(context, () async {
                                final r = await editRecord(
                                  context,
                                  withdraw
                                      ? 'Withdraw allocation'
                                      : 'Add contribution',
                                  [
                                    const RecordField(
                                      'amount',
                                      'Amount',
                                      kind: 'money',
                                    ),
                                    RecordField(
                                      'entryId',
                                      'Source transaction',
                                      choices: {
                                        '': 'Virtual allocation',
                                        for (final e in store.entries.where(
                                          (e) =>
                                              e.confirmed &&
                                              [
                                                'transfer',
                                                'investment',
                                              ].contains(e.type),
                                        ))
                                          e.id:
                                              '${dayKey(e.date)} · ${Money.formatPaise(e.amount)}',
                                      },
                                    ),
                                  ],
                                );
                                if (r != null) {
                                  await finance.allocate(
                                    goal['id'] as String,
                                    r['amount'] as int,
                                    withdrawal: withdraw,
                                    entryId: r['entryId'] == ''
                                        ? null
                                        : r['entryId'] as String?,
                                  );
                                }
                              }),
                              child: Text(withdraw ? 'Withdraw' : 'Contribute'),
                            ),
                        ],
                      ),
                      for (final c
                          in store
                              .list('savingsContributions')
                              .where(
                                (c) =>
                                    c['goalId'] == goal['id'] &&
                                    c['deleted'] != true,
                              ))
                        ListTile(
                          dense: true,
                          title: Text(
                            '${c['withdrawal'] == true ? 'Withdrawal' : 'Contribution'} · ${Money.formatPaise(c['amount'] as int)}',
                          ),
                          subtitle: Text(
                            '${c['date']} · ${c['actual'] == true ? 'Linked actual transfer' : 'Virtual allocation'}',
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (store.list('goals').isEmpty)
          empty('Create a savings goal to plan contributions.'),
      ],
    );
  }
}

class ExpenseTemplatesPage extends StatelessWidget {
  const ExpenseTemplatesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    return PageBody(
      title: 'Quick expense templates',
      actions: [
        IconButton(
          onPressed: () => perform(context, () => edit(context, null)),
          icon: const Icon(Icons.add),
          tooltip: 'Add template',
        ),
      ],
      children: [
        const AppText(
          'Tap a template to review and save. Templates never record an expense automatically.',
        ),
        for (final t
            in store
                .list('expenseTemplates')
                .where((t) => t['deleted'] != true))
          ListTile(
            title: Text(
              '${t['name']} · ${Money.formatPaise(t['amount'] as int)}',
            ),
            subtitle: Text(store.categories[t['category']] ?? 'Others'),
            onTap: () => openPage(
              context,
              EntryForm(
                entry: Entry(
                  amount: t['amount'] as int,
                  category: t['category'] as String,
                  merchant: '${t['merchant'] ?? t['name']}',
                ),
              ),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => perform(context, () => edit(context, t)),
            ),
          ),
      ],
    );
  }

  Future<void> edit(BuildContext context, Map<String, dynamic>? t) async {
    final store = LedgerScope.of(context).store;
    final r = await editRecord(context, 'Expense template', [
      const RecordField('name', 'Template name'),
      const RecordField('amount', 'Amount', kind: 'money'),
      RecordField('category', 'Category', choices: store.categories),
      const RecordField('merchant', 'Merchant', required: false),
      const RecordField('deleted', 'Delete template', kind: 'bool'),
    ], initial: t ?? {});
    if (r != null) {
      await store.put(
        'expenseTemplates',
        t?['id'] as String? ?? const Uuid().v4(),
        {...?(t), ...r},
      );
    }
  }
}

class MerchantRulesPage extends StatelessWidget {
  const MerchantRulesPage({super.key});
  Future<void> edit(BuildContext context, Map<String, dynamic>? rule) async {
    final store = LedgerScope.of(context).store;
    final r = await editRecord(context, 'Merchant category rule', [
      const RecordField('name', 'Merchant keyword'),
      RecordField('category', 'Category', choices: store.categories),
      const RecordField('sender', 'Sender or bank (optional)', required: false),
      const RecordField(
        'account',
        'Account last four digits (optional)',
        required: false,
      ),
      const RecordField('deleted', 'Delete rule', kind: 'bool'),
    ], initial: rule ?? {});
    if (r != null) {
      if ('${r['account'] ?? ''}'.isNotEmpty &&
          !RegExp(r'^\d{4}$').hasMatch('${r['account']}')) {
        throw const FormatException('Enter only the last four account digits');
      }
      await store.put(
        'merchantRules',
        rule?['id'] as String? ?? const Uuid().v4(),
        {...?(rule), ...r, 'confidence': 95},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    return PageBody(
      title: 'Merchant category learning',
      actions: [
        IconButton(
          onPressed: () => perform(context, () => edit(context, null)),
          icon: const Icon(Icons.add),
          tooltip: 'Add rule',
        ),
      ],
      children: [
        const AppText(
          'Your category corrections are learned locally. Rules suggest categories; they never approve transactions.',
        ),
        for (final rule
            in store.list('merchantRules').where((r) => r['deleted'] != true))
          ListTile(
            title: Text(
              '${rule['name']} → ${store.categories[rule['category']] ?? rule['category']}',
            ),
            subtitle: Text(
              'Confidence ${rule['confidence'] ?? 95}% · ${rule['sender'] ?? 'Any sender'} · ${rule['account'] ?? 'Any account'}',
            ),
            onTap: () => perform(context, () => edit(context, rule)),
          ),
        for (final rule in store.list('merchants'))
          ListTile(
            title: Text(
              '${rule['name'] ?? 'Legacy learned merchant'} → ${store.categories[rule['category']] ?? rule['category']}',
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Forget learned category',
              onPressed: () => perform(
                context,
                () => store.remove('merchants', rule['id'] as String),
              ),
            ),
          ),
      ],
    );
  }
}

class FinancialInsightsPage extends StatelessWidget {
  const FinancialInsightsPage({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Recorded spending patterns',
    children: [
      Metric(
        'Reserved active-cycle commitments',
        Money.formatPaise(SmartBudget(LedgerScope.of(context).store).reserved),
      ),
      if (LedgerScope.of(context).store
              .stats()
              .month
              .where((e) => e.consumption)
              .map((e) => dayKey(e.date))
              .toSet()
              .length >=
          7)
        Metric(
          'Estimated calendar-month spending plan',
          Money.formatPaise(
            projectedWithRecurring(
              LedgerScope.of(context).store,
              LedgerScope.of(context).store.stats(),
            ),
          ),
          subtitle: 'Recorded variable-spending pace plus confirmed recurring spending and unpaid upcoming scheduled commitments. An estimate, not a bank balance.',
        ),
      for (final s in SpendingAnalysis(
        LedgerScope.of(context).store,
      ).insights())
        ListTile(leading: const Icon(Icons.insights), title: Text(s)),
    ],
  );
}
