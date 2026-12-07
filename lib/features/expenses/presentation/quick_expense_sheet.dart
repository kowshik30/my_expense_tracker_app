import '../../receipts/presentation/receipt_scanner.dart';
import '../../settings/presentation/settings.dart';
import '../../planning/presentation/financial_pages.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';

Future<bool?> showQuickExpenseSheet(BuildContext context) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Add Expense', style: Theme.of(context).textTheme.titleLarge),
            ListTile(
              leading: const Icon(Icons.bolt_outlined),
              title: const Text('Quick Expense Templates'),
              onTap: () {
                Navigator.pop(sheet);
                openPage(context, const ExpenseTemplatesPage());
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Manual Entry'),
              onTap: () async {
                Navigator.pop(sheet);
                await showManualExpenseSheet(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Scan Receipt'),
              onTap: () {
                Navigator.pop(sheet);
                openPage(context, const ReceiptScannerPage());
              },
            ),
            ListTile(
              leading: const Icon(Icons.message_outlined),
              title: const Text('Paste Transaction Message'),
              onTap: () {
                Navigator.pop(sheet);
                openPage(context, const DetectionPage());
              },
            ),
          ],
        ),
      ),
    );
Future<bool?> showManualExpenseSheet(BuildContext context) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      barrierColor: Colors.black.withValues(alpha: .35),
      builder: (_) => const QuickExpenseSheet(),
    );

class QuickExpenseSheet extends StatefulWidget {
  const QuickExpenseSheet({super.key});
  @override
  State<QuickExpenseSheet> createState() => _QuickExpenseSheetState();
}

class _QuickExpenseSheetState extends State<QuickExpenseSheet> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(), merchant = TextEditingController();
  String category = 'food', method = 'UPI';
  DateTime date = indiaNow();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    merchant.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    final store = LedgerScope.of(context).store;
    try {
      final e = Entry(
        amount: parseMoney(amount.text),
        category: category,
        type: category == 'investments' ? 'investment' : 'expense',
        merchant: merchant.text.trim(),
        method: method,
        date: date,
      );
      await store.save(e);
      await HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not save this expense. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final scheme = Theme.of(context).colorScheme;
    final categories = {...store.categories};
    if (!categories.containsKey(category)) {
      category = categories.keys.firstOrNull ?? 'other';
    }
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add expense',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: saving ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, size: 21),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('quick-amount'),
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      color: scheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 16, right: 8),
                        child: Text(
                          '₹',
                          style: TextStyle(
                            fontSize: 32,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(minWidth: 40),
                      hintText: '0.00',
                      labelText: 'Amount',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                    ),
                    validator: (v) {
                      try {
                        parseMoney(v ?? '');
                        return null;
                      } on FormatException {
                        return 'Enter a valid amount';
                      }
                    },
                  ),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<String>(
                    key: ValueKey('quick-category-$category'),
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      prefixIcon: Icon(Icons.category_outlined, size: 20),
                    ),
                    items: [
                      for (final c in categories.entries)
                        DropdownMenuItem(
                          value: c.key,
                          child: Text(c.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => category = v!),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('quick-merchant'),
                    controller: merchant,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Merchant or description',
                      hintText: 'Where was it spent?',
                      prefixIcon: Icon(Icons.storefront_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: method,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Payment method',
                      prefixIcon: Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 20,
                      ),
                    ),
                    items: [
                      for (final m in paymentMethods)
                        DropdownMenuItem(value: m, child: Text(m)),
                    ],
                    onChanged: (v) => setState(() => method = v!),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    leading: const Icon(
                      Icons.calendar_today_outlined,
                      size: 20,
                    ),
                    title: const Text('Date', style: TextStyle(fontSize: 12)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          sameDay(date, indiaNow())
                              ? 'Today'
                              : DateFormat('d MMM yyyy').format(date),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right, size: 17),
                      ],
                    ),
                    onTap: () async {
                      final result = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: indiaNow(),
                      );
                      if (result != null && mounted) {
                        final now = indiaNow();
                        setState(
                          () => date = DateTime(
                            result.year,
                            result.month,
                            result.day,
                            now.hour,
                            now.minute,
                          ),
                        );
                      }
                    },
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('quick-save'),
                      onPressed: saving ? null : save,
                      icon: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded, size: 20),
                      label: Text(saving ? 'Saving…' : 'Save Expense'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
