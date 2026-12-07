import '../../../core/localization/strings.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';
import '../../../core/services/financial_foundation.dart';

class EntryForm extends StatefulWidget {
  const EntryForm({
    super.key,
    this.entry,
    this.duplicate = false,
    this.initialCategory,
    this.initialAmount,
  });
  final Entry? entry;
  final bool duplicate;
  final String? initialCategory;
  final int? initialAmount;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  late Entry entry;
  bool saving = false;
  bool categoryChosen = true;
  bool get reviewingDetection =>
      widget.entry != null &&
      ['pending', 'later'].contains(widget.entry!.status);
  @override
  void initState() {
    super.initState();
    entry =
        widget.entry?.copy() ??
        Entry(
          amount: widget.initialAmount ?? 0,
          category: widget.initialCategory ?? 'food',
        );
    if (widget.duplicate) {
      entry = Entry.fromJson({
        ...entry.toJson(),
        'id': const Uuid().v4(),
        'date': indiaNow().toIso8601String(),
        'source': 'manual',
        'sourceId': '',
        'reference': '',
        'status': 'confirmed',
        'created': DateTime.now().toUtc().toIso8601String(),
        'possibleDuplicate': '',
      });
    }
    categoryChosen = !reviewingDetection;
    final values = {
      'amount': entry.amount == 0 ? '' : moneyInput(entry.amount),
      'merchant': entry.merchant,
      'description': entry.description,
      'subcategory': entry.subcategory,
      'account': entry.account,
      'reference': entry.reference,
      'tags': entry.tags,
    };
    for (final e in values.entries) {
      controllers[e.key] = TextEditingController(text: e.value);
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    await perform(context, () async {
      final store = LedgerScope.of(context).store;
      final nextAmount = parseMoney(controllers['amount']!.text);
      if (widget.entry != null &&
          nextAmount != widget.entry!.amount &&
          store
              .list('splits')
              .any((s) => s['entryId'] == entry.id && s['deleted'] != true)) {
        throw const FormatException(
          'Use Edit split in Split Expenses to change this bill’s shares',
        );
      }
      entry.amount = nextAmount;
      entry.merchant = controllers['merchant']!.text.trim();
      entry.description = controllers['description']!.text.trim();
      entry.subcategory = controllers['subcategory']!.text.trim();
      entry.account = maskAccount(controllers['account']!.text);
      entry.reference = controllers['reference']!.text.trim();
      entry.tags = controllers['tags']!.text.trim();
      if (entry.type == 'refund') {
        final original = store.entries
            .where(
              (e) =>
                  e.id == entry.linkedId && e.type == 'expense' && e.confirmed,
            )
            .firstOrNull;
        if (original == null) {
          throw const FormatException(
            'Link this refund to its original expense',
          );
        }
        final refunded = store.entries
            .where(
              (e) =>
                  e.id != entry.id &&
                  e.linkedId == original.id &&
                  e.type == 'refund' &&
                  e.confirmed,
            )
            .fold(0, (s, e) => s + e.amount);
        if (refunded + entry.amount > original.amount) {
          throw const FormatException(
            'Refund exceeds the unrefunded original amount',
          );
        }
        entry.category = original.category;
        entry.essential = original.essential;
      }
      if (entry.status == 'pending' || entry.status == 'later') {
        entry.status = 'confirmed';
        entry.possibleDuplicate = '';
      }
      if (entry.category == 'investments' && entry.type == 'expense') {
        entry.type = 'investment';
      }
      await store.save(entry);
      await HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final categories = {
      ...store.categories,
      if (!store.categories.containsKey(entry.category))
        entry.category: defaultCategories[entry.category] ?? entry.category,
    };
    Widget text(String key, String label, {bool required = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controllers[key],
        decoration: InputDecoration(
          labelText: tr(context, label),
          prefixText: key == 'amount' ? '₹ ' : null,
        ),
        keyboardType: key == 'amount'
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        validator: (v) {
          if (key == 'amount') {
            try {
              parseMoney(v ?? '');
            } on FormatException catch (e) {
              return e.message;
            }
          }
          return required && (v ?? '').isEmpty ? 'Required' : null;
        },
        onChanged: key == 'merchant'
            ? (v) {
                setState(() => entry.category = store.suggest(v));
              }
            : null,
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: AppText(
          widget.entry == null ||
                  widget.duplicate ||
                  !store.entries.any((e) => e.id == entry.id)
              ? 'Add transaction'
              : 'Edit transaction',
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: saving ? null : save,
            icon: saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: AppText(
              saving
                  ? 'Saving…'
                  : reviewingDetection
                  ? 'Add transaction'
                  : 'Save transaction',
            ),
          ),
        ),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            text('amount', 'Amount', required: true),
            Wrap(
              spacing: 8,
              children: [
                for (final amount in [5000, 10000, 20000, 50000])
                  ActionChip(
                    label: AppText('₹${amount ~/ 100}'),
                    onPressed: () =>
                        controllers['amount']!.text = moneyInput(amount),
                  ),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final key in ['food', 'tea', 'transport', 'shopping'])
                  ActionChip(
                    label: AppText(store.categories[key] ?? key),
                    onPressed: () => setState(() {
                      entry.category = key;
                      categoryChosen = true;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: entry.type,
              decoration: InputDecoration(
                labelText: tr(context, 'Transaction type'),
              ),
              items: [
                for (final t in transactionTypes.entries)
                  DropdownMenuItem(value: t.key, child: AppText(t.value)),
              ],
              onChanged: (v) => setState(() {
                entry.type = v!;
                entry.cashDirection = null;
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey((entry.category, categoryChosen)),
              initialValue: categoryChosen ? entry.category : null,
              decoration: InputDecoration(
                labelText: tr(
                  context,
                  reviewingDetection ? 'Choose category' : 'Category',
                ),
              ),
              hint: const Text('Select a category'),
              validator: (v) =>
                  v == null ? 'Choose a category before adding' : null,
              isExpanded: true,
              items: [
                for (final c in categories.entries)
                  DropdownMenuItem(value: c.key, child: AppText(c.value)),
              ],
              onChanged: (v) => setState(() {
                entry.category = v!;
                categoryChosen = true;
              }),
            ),
            const SizedBox(height: 12),
            text('merchant', 'Merchant / payer'),
            text('description', 'Description'),
            if (entry.type == 'refund')
              DropdownButtonFormField<String>(
                initialValue: entry.linkedId.isEmpty ? null : entry.linkedId,
                decoration: InputDecoration(
                  labelText: tr(context, 'Original expense'),
                ),
                isExpanded: true,
                items: [
                  for (final e in store.entries.where(
                    (e) => e.confirmed && e.type == 'expense',
                  ))
                    DropdownMenuItem(
                      value: e.id,
                      child: AppText(
                        '${e.merchant} · ₹${moneyInput(e.amount)} · ${dayKey(e.date)}',
                      ),
                    ),
                ],
                onChanged: (v) => entry.linkedId = v!,
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: paymentMethods.contains(entry.method)
                  ? entry.method
                  : 'Other',
              decoration: InputDecoration(
                labelText: tr(context, 'Payment method'),
              ),
              items: [
                for (final p in paymentMethods)
                  DropdownMenuItem(value: p, child: AppText(p)),
              ],
              onChanged: (v) => entry.method = v!,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: entry.nature,
              decoration: const InputDecoration(
                labelText: 'Spending classification',
              ),
              items: [
                for (final n in ['essential', 'non-essential', 'unclassified'])
                  DropdownMenuItem(value: n, child: Text(n)),
              ],
              onChanged: (v) => setState(() {
                entry.classification = v;
                entry.essential = v == 'essential';
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue:
                  FinancialLedger(store).accounts
                      .any((a) => a['id'] == entry.accountId)
                  ? entry.accountId
                  : '',
              decoration: const InputDecoration(labelText: 'Tracked account'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Unassigned')),
                for (final a in FinancialLedger(store).accounts)
                  DropdownMenuItem(
                    value: a['id'] as String,
                    child: Text('${a['name']}'),
                  ),
              ],
              onChanged: (v) => entry.accountId = v ?? '',
            ),
            if ([
              'transfer',
              'settlement',
              'investment',
              'redemption',
            ].contains(entry.type))
              DropdownButtonFormField<String>(
                initialValue:
                    FinancialLedger(store).accounts
                        .any((a) => a['id'] == entry.toAccountId)
                    ? entry.toAccountId
                    : '',
                decoration: const InputDecoration(
                  labelText: 'Destination account',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('External / unspecified'),
                  ),
                  for (final a in FinancialLedger(store).accounts)
                    DropdownMenuItem(
                      value: a['id'] as String,
                      child: Text('${a['name']}'),
                    ),
                ],
                onChanged: (v) => entry.toAccountId = v ?? '',
              ),
            SwitchListTile(
              title: const AppText('Recurring payment'),
              value: entry.recurring,
              onChanged: (v) => setState(() => entry.recurring = v),
            ),
            ListTile(
              title: const AppText('Transaction date and time · Asia/Kolkata'),
              subtitle: AppText(
                '${dayKey(entry.date)} ${TimeOfDay.fromDateTime(entry.date).format(context)}',
              ),
              trailing: const Icon(Icons.schedule),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: entry.date,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (d == null || !context.mounted) return;
                final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(entry.date),
                );
                if (t != null && mounted) {
                  setState(
                    () => entry.date = DateTime(
                      d.year,
                      d.month,
                      d.day,
                      t.hour,
                      t.minute,
                    ),
                  );
                }
              },
            ),
            ExpansionTile(
              title: const AppText('More details'),
              children: [
                text('subcategory', 'Subcategory'),
                text('account', 'Account / wallet (stored masked)'),
                text('reference', 'Transaction reference'),
                text('tags', 'Tags, separated by commas'),
                DropdownButtonFormField<String>(
                  initialValue: entry.regret,
                  decoration: InputDecoration(
                    labelText: tr(
                      context,
                      'How do you feel about this purchase?',
                    ),
                  ),
                  items: [
                    for (final r in [
                      '',
                      'worthwhile',
                      'unnecessary',
                      'regretted',
                    ])
                      DropdownMenuItem(
                        value: r,
                        child: AppText(r.isEmpty ? 'Not rated' : r),
                      ),
                  ],
                  onChanged: (v) => entry.regret = v!,
                ),
                ListTile(
                  leading: const Icon(Icons.receipt),
                  title: AppText(
                    entry.receipt.isEmpty
                        ? 'Attach receipt'
                        : 'Receipt attached (encrypted locally)',
                  ),
                  trailing: entry.receipt.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => entry.receipt = ''),
                        ),
                  onTap: () => perform(context, () async {
                    final image = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 1600,
                      imageQuality: 80,
                    );
                    if (image == null) return;
                    final bytes = await image.readAsBytes();
                    if (bytes.length > 5 * 1024 * 1024) {
                      throw const FormatException(
                        'Receipt must be smaller than 5 MB',
                      );
                    }
                    final id = const Uuid().v4();
                    await store.put('receipts', id, {
                      'data': base64Encode(bytes),
                    }, queue: false);
                    if (mounted) setState(() => entry.receipt = id);
                  }),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
