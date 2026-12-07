import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as imaging;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/receipts/receipt_parser.dart';
import '../../../core/utils/money.dart';
import '../../../shared/models/models.dart';
import '../../../shared/widgets/common.dart';

Uint8List transformReceipt(Map<String, dynamic> values) {
  var image = imaging.decodeImage(values['bytes'] as Uint8List);
  if (image == null) {
    throw const FormatException('Unsupported or unreadable image');
  }
  image = imaging.bakeOrientation(image);
  if (image.width > 2400) image = imaging.copyResize(image, width: 2400);
  if (values['rotate'] == true) image = imaging.copyRotate(image, angle: 90);
  final left = values['left'] as double? ?? 0,
      right = values['right'] as double? ?? 0,
      top = values['top'] as double? ?? 0,
      bottom = values['bottom'] as double? ?? 0;
  image = imaging.copyCrop(
    image,
    x: (image.width * left).round(),
    y: (image.height * top).round(),
    width: (image.width * (1 - left - right)).round().clamp(1, image.width),
    height: (image.height * (1 - top - bottom)).round().clamp(1, image.height),
  );
  return Uint8List.fromList(imaging.encodeJpg(image, quality: 88));
}

class ReceiptDevice {
  const ReceiptDevice();
  Future<XFile?> pick(ImageSource source) =>
      ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 90);
}

class ReceiptScannerPage extends StatefulWidget {
  const ReceiptScannerPage({
    super.key,
    this.initialImage,
    this.device = const ReceiptDevice(),
  });
  final ReceiptDevice device;
  final Uint8List? initialImage;
  @override
  State<ReceiptScannerPage> createState() => _ReceiptScannerPageState();
}

class _ReceiptScannerPageState extends State<ReceiptScannerPage> {
  Uint8List? image;
  bool busy = false;
  String? error;
  final trims = <String, double>{'left': 0, 'right': 0, 'top': 0, 'bottom': 0};
  @override
  void initState() {
    super.initState();
    image = widget.initialImage;
  }

  Future<void> pick(ImageSource source) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final picked = await widget.device.pick(source);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 12 * 1024 * 1024) {
        throw const FormatException('Choose a receipt image under 12 MB');
      }
      final normalized = await compute(transformReceipt, {'bytes': bytes});
      if (mounted) setState(() => image = normalized);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException ? e.message : 'Camera or gallery unavailable. Check permission, or use manual entry.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> transform({bool rotate = false}) async {
    if (image == null) return;
    setState(() => busy = true);
    try {
      final result = await compute(transformReceipt, {
        'bytes': image!,
        ...trims,
        'rotate': rotate,
      });
      if (mounted) {
        setState(() {
          image = result;
          for (final key in trims.keys) {
            trims[key] = 0;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not edit this image. Try another receipt.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> recognize() async {
    if (image == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    File? file;
    try {
      final directory = await getTemporaryDirectory();
      file = File('${directory.path}/receipt-${const Uuid().v4()}.jpg');
      await file.writeAsBytes(image!, flush: true);
      final text = await const MethodChannel('selavu/device')
          .invokeMethod<String>('recognizeReceipt', file.path)
          .timeout(const Duration(seconds: 45));
      if (text == null || text.trim().isEmpty) {
        throw const FormatException(
          'No readable text found. Try a sharper Latin-script receipt or enter the details manually.',
        );
      }
      final draft = ReceiptParser().parse(text);
      if (mounted) {
        final saved = await openPage<bool>(
          context,
          ReceiptApprovalPage(draft: draft, image: image!),
        );
        if (saved == true && mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException ? e.message : 'Receipt reading failed. Use a clear Latin-script image, or enter the expense manually.',
        );
      }
    } finally {
      if (file != null && await file.exists()) await file.delete();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    title: 'Scan Receipt',
    children: [
      const Text(
        'On-device text recognition. Receipt images stay in private local storage and are not sent to AI services.',
      ),
      Wrap(
        spacing: 8,
        children: [
          FilledButton.icon(
            onPressed: busy ? null : () => pick(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('Camera'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : () => pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Gallery'),
          ),
        ],
      ),
      if (image == null)
        empty(
          'Capture or select a clear receipt. Review every extracted field before adding.',
        )
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(image!, height: 280, fit: BoxFit.contain),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: busy ? null : () => transform(rotate: true),
              icon: const Icon(Icons.rotate_right),
              label: const Text('Rotate 90°'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: busy ? null : transform,
              icon: const Icon(Icons.crop),
              label: const Text('Apply crop'),
            ),
          ],
        ),
        ExpansionTile(
          title: const Text('Crop edges'),
          children: [
            for (final key in trims.keys)
              Row(
                children: [
                  SizedBox(width: 60, child: Text(key)),
                  Expanded(
                    child: Slider(
                      value: trims[key]!,
                      min: 0,
                      max: .45,
                      divisions: 45,
                      label: '${(trims[key]! * 100).round()}%',
                      onChanged: busy
                          ? null
                          : (v) => setState(() => trims[key] = v),
                    ),
                  ),
                ],
              ),
          ],
        ),
        FilledButton.icon(
          onPressed: busy ? null : recognize,
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Extract receipt details'),
        ),
      ],
      if (busy) const LinearProgressIndicator(),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      const Text(
        'Blurry images and unsupported scripts may need manual correction. Amounts are never saved automatically.',
      ),
    ],
  );
}

class ReceiptApprovalPage extends StatefulWidget {
  const ReceiptApprovalPage({
    super.key,
    required this.draft,
    required this.image,
  });
  final ReceiptDraft draft;
  final Uint8List image;
  @override
  State<ReceiptApprovalPage> createState() => _ReceiptApprovalPageState();
}

class _ReceiptApprovalPageState extends State<ReceiptApprovalPage> {
  final form = GlobalKey<FormState>();
  late final TextEditingController merchant, amount, number, tax;
  late DateTime date;
  late String method, category;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    merchant = TextEditingController(text: d.merchant);
    amount = TextEditingController(
      text: d.amount == null ? '' : moneyInput(d.amount!),
    );
    number = TextEditingController(text: d.number);
    tax = TextEditingController(text: d.tax == null ? '' : moneyInput(d.tax!));
    date = d.date ?? indiaNow();
    method = d.method;
    category = d.category;
  }

  @override
  void dispose() {
    for (final c in [merchant, amount, number, tax]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> confirm() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    await perform(context, () async {
      final store = LedgerScope.of(context).store;
      final draft = ReceiptDraft(
        merchant: merchant.text.trim(),
        amount: parseMoney(amount.text),
        date: date,
        number: number.text.trim(),
        category: category,
      );
      final matches = ReceiptParser().duplicates(draft, store.entries);
      Entry? attach;
      if (matches.isNotEmpty) {
        final result = await showDialog<String>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Possible duplicate receipt'),
            content: Text(
              '${matches.first.merchant} · ${Money.formatPaise(matches.first.amount)} is already recorded. Attach this image to that expense, or explicitly add a separate purchase.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, 'cancel'),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, 'attach'),
                child: const Text('Attach to existing'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c, 'separate'),
                child: const Text('Add separately'),
              ),
            ],
          ),
        );
        if (result == null || result == 'cancel') return;
        if (result == 'attach') attach = matches.first;
      }
      if (widget.image.length > 5 * 1024 * 1024) {
        throw const FormatException('Cropped receipt must be under 5 MB');
      }
      final parsedTax = tax.text.trim().isEmpty ? null : parseMoney(tax.text);
      if (parsedTax != null && parsedTax > draft.amount!) {
        throw const FormatException('Tax cannot exceed the final amount');
      }
      final receipt = const Uuid().v4();
      await store.put('receipts', receipt, {
        'data': base64Encode(widget.image),
        'receiptNumber': number.text.trim(),
        'tax': tax.text.trim().isEmpty ? null : parseMoney(tax.text),
      }, queue: false);
      final entry =
          attach?.copy() ??
          Entry(
            amount: draft.amount!,
            merchant: draft.merchant,
            category: category,
            date: date,
            method: method,
            reference: number.text.trim(),
            source: 'receipt',
            sourceId: receipt,
          );
      entry.receipt = receipt;
      if (parsedTax != null) entry.taxAmount = parsedTax;
      await store.save(entry);
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    Widget field(
      String key,
      String label,
      TextEditingController c, {
      bool money = false,
      bool required = false,
    }) => TextFormField(
      controller: c,
      keyboardType: money
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: widget.draft.uncertain.contains(key)
            ? 'Uncertain — please verify'
            : null,
        suffixIcon: widget.draft.uncertain.contains(key)
            ? Icon(
                Icons.warning_amber,
                color: Theme.of(context).colorScheme.tertiary,
              )
            : null,
      ),
      validator: (v) {
        if (required && (v ?? '').trim().isEmpty) return 'Required';
        if (money && (v ?? '').isNotEmpty) {
          try {
            parseMoney(v!);
          } on FormatException {
            return 'Enter a valid amount';
          }
        }
        return null;
      },
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Review Receipt')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: saving ? null : confirm,
            child: Text(saving ? 'Saving…' : 'Confirm Expense'),
          ),
        ),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Image.memory(widget.image, height: 180, fit: BoxFit.contain),
            const SizedBox(height: 16),
            const Text(
              'Verify the extracted fields. Nothing has been recorded yet.',
            ),
            field('merchant', 'Merchant', merchant, required: true),
            const SizedBox(height: 12),
            field(
              'amount',
              'Final payable amount ₹',
              amount,
              money: true,
              required: true,
            ),
            const SizedBox(height: 12),
            ListTile(
              title: const Text('Transaction date'),
              subtitle: Text(
                '${dayKey(date)}${widget.draft.uncertain.contains('date') ? ' · please verify' : ''}',
              ),
              trailing: const Icon(Icons.calendar_month),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (d != null) setState(() => date = d);
              },
            ),
            field('number', 'Receipt / bill number', number),
            const SizedBox(height: 12),
            field('tax', 'Tax amount ₹ (optional)', tax, money: true),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: method,
              decoration: const InputDecoration(labelText: 'Payment method'),
              items: [
                for (final m in paymentMethods)
                  DropdownMenuItem(value: m, child: Text(m)),
              ],
              onChanged: (v) => method = v!,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(
                labelText: 'Suggested category — verify',
              ),
              isExpanded: true,
              items: [
                for (final c in {
                  ...store.categories,
                  if (!store.categories.containsKey(category))
                    category: defaultCategories[category] ?? category,
                }.entries)
                  DropdownMenuItem(value: c.key, child: Text(c.value)),
              ],
              onChanged: (v) => category = v!,
            ),
          ],
        ),
      ),
    );
  }
}
