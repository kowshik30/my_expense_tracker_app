import '../../shared/models/models.dart';
import '../notifications/sms_parser.dart';

class ReceiptDraft {
  const ReceiptDraft({
    this.merchant = '',
    this.amount,
    this.date,
    this.number = '',
    this.tax,
    this.method = 'Other',
    this.category = 'other',
    this.uncertain = const {},
  });
  final String merchant, number, method, category;
  final int? amount, tax;
  final DateTime? date;
  final Set<String> uncertain;
}

class ReceiptParser {
  ReceiptDraft parse(String text, {DateTime? at}) {
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final candidates = <(int, int)>[];
    int? tax, partsTax;
    String number = '';
    DateTime? date;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      final amounts = RegExp(
        r'(?<![A-Za-z0-9])([0-9][0-9,]*\.[0-9]{1,2}|[0-9][0-9,]*)(?![0-9.%])',
      ).allMatches(line).toList();
      int? amount;
      if (amounts.isNotEmpty) {
        try {
          amount = parseMoney(amounts.last.group(1)!);
        } on FormatException {
          /* Review manually. */
        }
      }
      if (amount == null &&
          i + 1 < lines.length &&
          RegExp(
            r'^(?:(?:grand total|net payable|total payable|amount paid|total)[:\s]*|(?:cgst|sgst|igst|total tax|tax amount)\b.*)$',
            caseSensitive: false,
          ).hasMatch(line)) {
        final next = RegExp(
          r'^\s*(?:INR|Rs\.?|₹)?\s*([\d,]+(?:\.\d{1,2})?)\s*$',
          caseSensitive: false,
        ).firstMatch(lines[i + 1]);
        if (next != null) {
          try {
            amount = parseMoney(next.group(1)!);
          } on FormatException {
            /* Review manually. */
          }
        }
      }
      if (amount != null) {
        if (RegExp(r'^(?:total\s+(?:gst|tax)|gst\s+total|tax\s+amount)')
            .hasMatch(lower)) {
          tax = amount;
        } else if (RegExp(r'^(?:cgst|sgst|igst)\b').hasMatch(lower)) {
          partsTax = (partsTax ?? 0) + amount;
        }
        if (!RegExp(
          r'^(?:sub\s*total|total\s+(?:gst|tax|items|qty|savings)|tax|cgst|sgst|igst|gst|discount|round|cash|change|balance)',
        ).hasMatch(lower)) {
          final score =
              RegExp(
                r'grand\s*total|net\s*(?:payable|amount)|amount\s*(?:paid|payable)|total\s*(?:payable|paid)',
              ).hasMatch(lower)
              ? 3
              : RegExp(r'\btotal\b').hasMatch(lower)
              ? 2
              : 0;
          if (score > 0) candidates.add((score, amount));
        }
      }
      final ref = RegExp(
        r'\b(?:receipt|bill|invoice)\s*(?:no\.?|number|#|id)\s*[:#-]?\s*([A-Za-z0-9/-]+)',
        caseSensitive: false,
      ).firstMatch(line);
      if (ref != null) number = ref.group(1)!;
      final d = RegExp(r'\b(\d{1,2})[-/](\d{1,2})[-/](\d{4}|\d{2})\b')
          .firstMatch(line);
      if (d != null) {
        final year = int.parse(d[3]!) + (d[3]!.length == 2 ? 2000 : 0);
        final parsed = DateTime(year, int.parse(d[2]!), int.parse(d[1]!));
        if (parsed.day == int.parse(d[1]!) &&
            parsed.month == int.parse(d[2]!)) {
          date = parsed;
        }
      }
      final iso = RegExp(r'\b\d{4}-\d{2}-\d{2}\b').firstMatch(line);
      if (iso != null) date = DateTime.tryParse(iso.group(0)!);
    }
    candidates.sort((a, b) => b.$1.compareTo(a.$1));
    final top = candidates.isEmpty ? null : candidates.first;
    final conflicting =
        top != null &&
        candidates
                .where((c) => c.$1 == top.$1)
                .map((c) => c.$2)
                .toSet()
                .length >
            1;
    final merchant =
        lines
            .where(
              (s) =>
                  RegExp(r'[A-Za-z]{3}').hasMatch(s) &&
                  !RegExp(
                    r'^(tax invoice|invoice|receipt|bill|gstin|date|tel|phone|www|address|subtotal|sub total|grand total|net payable|total|amount|cgst|sgst|igst|discount|cash|change|payment)\b',
                    caseSensitive: false,
                  ).hasMatch(s),
            )
            .firstOrNull ??
        '';
    final lower = text.toLowerCase();
    final method = lower.contains('upi')
        ? 'UPI'
        : lower.contains('credit card')
        ? 'Credit card'
        : lower.contains('card')
        ? 'Debit card'
        : lower.contains('cash')
        ? 'Cash'
        : 'Other';
    var category = SmsTransactionParser.suggest(merchant);
    if (category == 'other') {
      category =
          RegExp(
            r'restaurant|cafe|dining|kitchen',
            caseSensitive: false,
          ).hasMatch(merchant)
          ? 'food'
          : RegExp(r'pharmacy|medical', caseSensitive: false).hasMatch(merchant)
          ? 'health'
          : RegExp(r'petrol|fuel', caseSensitive: false).hasMatch(merchant)
          ? 'fuel'
          : RegExp(
              r'supermarket|grocery|groceries',
              caseSensitive: false,
            ).hasMatch(merchant)
          ? 'groceries'
          : RegExp(r'hotel', caseSensitive: false).hasMatch(merchant)
          ? 'travel'
          : 'other';
    }
    return ReceiptDraft(
      merchant: merchant,
      amount: top?.$2,
      date: date,
      number: number,
      tax: tax ?? partsTax,
      method: method,
      category: category,
      uncertain: {
        if (merchant.isEmpty) 'merchant',
        if (top == null || conflicting) 'amount',
        if (date == null) 'date',
        if (number.isEmpty) 'number',
        if (category == 'other') 'category',
        if (RegExp(
              r'\b(?:gst|cgst|sgst|igst|tax)\b',
              caseSensitive: false,
            ).hasMatch(text) &&
            tax == null &&
            partsTax == null)
          'tax',
      },
    );
  }

  List<Entry> duplicates(ReceiptDraft draft, Iterable<Entry> entries) => entries
      .where(
        (e) =>
            e.confirmed &&
            e.type == 'expense' &&
            e.amount == draft.amount &&
            ((draft.number.isNotEmpty && e.reference == draft.number) ||
                draft.merchant.trim().isNotEmpty &&
                    draft.date != null &&
                    e.date.difference(draft.date!).inDays.abs() <= 3 &&
                    (e.merchant.toLowerCase().contains(
                          draft.merchant.toLowerCase(),
                        ) ||
                        draft.merchant.toLowerCase().contains(
                          e.merchant.toLowerCase(),
                        ))),
      )
      .toList();
}
