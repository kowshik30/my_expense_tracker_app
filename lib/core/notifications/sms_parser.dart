import '../../shared/models/models.dart';

class SmsTransactionParser {
  SmsTransactionParser({this.amountPattern, this.senderRules = const {}});
  final String? amountPattern;
  final Map<String, String> senderRules;
  static final _ref = RegExp(
    r'\b(?:UPI\s*(?:Ref(?:erence)?|Txn(?:\s*ID)?)|UPI(?=\s*:)|UTR|Ref(?:erence)?(?:\s*(?:No|ID))?|Txn(?:\s*(?:No|ID))?)\s*[#:/.-]*\s*([A-Za-z0-9][A-Za-z0-9-]{4,})',
    caseSensitive: false,
  );
  SmsParseResult? parse(
    String message, {
    String sender = '',
    DateTime? receivedAt,
  }) {
    // Security advice appended to a completed bank alert is not an OTP request.
    final lower = message.toLowerCase().replaceFirst(
      RegExp(r"\b(?:never|do not|don't)\s+share\b[\s\S]*$"),
      '',
    );
    if (RegExp(
      r'\b(otp|one.time.password|failed|unsuccessful|declined|pending|processing|advertisement|offer|balance inquiry)\b',
    ).hasMatch(lower)) {
      return null;
    }
    final amount = _transactionAmount(message);
    if (amount == null) return null;
    final withdrawal = RegExp(r'\b(atm|withdrawn|withdrawal)\b')
        .hasMatch(lower);
    final repayment = RegExp(
      r'credit card.*(?:bill|repayment|payment)|(?:bill|repayment|payment).*credit card',
      caseSensitive: false,
    ).hasMatch(lower);
    final transfer = RegExp(
      r'\b(transferred|bank transfer|own account|self transfer|cash deposit|wallet top[ -]?up)\b',
    ).hasMatch(lower);
    final refund = RegExp(r'\b(refund|refunded|reversal|reversed)\b')
        .hasMatch(lower);
    final debit = RegExp(
      r'\b(debited|debitted|debit|spent|paid|purchase|purchased|sent|deducted|charged|dr)\b',
    ).hasMatch(lower);
    final credit = RegExp(r'\b(credited|credit|received|salary|cr)\b')
        .hasMatch(lower);
    if (!withdrawal &&
        !repayment &&
        !transfer &&
        !refund &&
        !debit &&
        !credit) {
      return null;
    }
    final merchant = RegExp(
      r'\b(?:at|to|for)\s+([a-zA-Z][a-zA-Z0-9 &._-]{1,45}?)(?=\s+(?:on|via|using|upi|ref|txn|from|by)\b|[;\n]|$)',
      caseSensitive: false,
    ).firstMatch(message)?.group(1)?.trim();
    final account = RegExp(
      r'(?:a/c|ac(?:ct)?|account|card)\s*(?:no\.?\s*)?[:.-]?\s*([xX*•]*\d{3,4})\b',
      caseSensitive: false,
    ).firstMatch(message)?.group(1);
    const banks = [
      'HDFC',
      'ICICI',
      'SBI',
      'Axis',
      'Kotak',
      'Canara',
      'PhonePe',
      'Paytm',
      'Google Pay',
    ];
    final bank =
        banks
            .where(
              (b) => '$sender $message'.toLowerCase().contains(b.toLowerCase()),
            )
            .firstOrNull ??
        senderRules[sender] ??
        '';
    var date = receivedAt ?? indiaNow();
    final dateMatch = RegExp(
      r'\b(\d{2})[-/](\d{2})[-/](\d{4}|\d{2})\b(?:\s+(\d{2}):(\d{2}))?',
    ).firstMatch(message);
    if (dateMatch != null) {
      date = DateTime(
        dateMatch[3]!.length == 2
            ? 2000 + int.parse(dateMatch[3]!)
            : int.parse(dateMatch[3]!),
        int.parse(dateMatch[2]!),
        int.parse(dateMatch[1]!),
        int.parse(dateMatch[4] ?? '${date.hour}'),
        int.parse(dateMatch[5] ?? '${date.minute}'),
      );
    }
    final cashback = RegExp(r'\bcash\s?back\b').hasMatch(lower);
    final loan = RegExp(r'\bloan\b').hasMatch(lower);
    final investment = RegExp(
      r'\b(sip|mutual fund|investment|stock purchase|fixed deposit)\b',
    ).hasMatch(lower);
    final type = withdrawal || repayment || transfer
        ? 'transfer/withdrawal'
        : cashback && credit
        ? 'cashback'
        : loan && credit
        ? 'loan_disbursement'
        : loan && debit
        ? 'loan_repayment'
        : investment && debit
        ? 'investment'
        : investment && credit
        ? 'redemption'
        : refund
        ? 'refund'
        : debit
        ? 'debit'
        : 'credit';
    final ref = _ref.firstMatch(message)?.group(1);
    final method = lower.contains('upi')
        ? 'UPI'
        : lower.contains('credit card')
        ? 'Credit card'
        : lower.contains('card')
        ? 'Debit card'
        : lower.contains('net banking')
        ? 'Net banking'
        : 'Other';
    return SmsParseResult(
      amountPaise: amount,
      merchant: merchant,
      suggestedCategoryId: RegExp(r'\bsalary\b').hasMatch(lower)
          ? 'salary'
          : RegExp(r'\binterest\b').hasMatch(lower) && credit
          ? 'interest'
          : suggest(merchant),
      transactionType: type,
      confidence: ref != null && merchant != null
          ? 95
          : merchant != null
          ? 85
          : 60,
      reference: ref,
      bank: bank,
      account: account,
      date: date,
      method: method,
      cashDirection: credit
          ? 'in'
          : debit || withdrawal
          ? 'out'
          : null,
    );
  }

  int? _transactionAmount(String message) {
    if (amountPattern?.trim().isNotEmpty == true) {
      try {
        final custom = RegExp(
          amountPattern!,
          caseSensitive: false,
        ).firstMatch(message);
        final captured = custom != null && custom.groupCount > 0
            ? custom.group(1)
            : null;
        if (captured != null) {
          return parseMoney(captured);
        }
      } on FormatException {
        // A currency-specific custom rule must not disable other bank formats.
      }
    }
    const number = r'([0-9][0-9,]*(?:\.\d{1,2})?)(?![\d.])';
    final amounts = <RegExpMatch>[];
    for (final pattern in [
      r'(?:INR|Rs\.?|Re\.?|₹)\s*[:.=-]?\s*' + number,
      number + r'\s*(?:INR|Rs\.?|rupees)\b',
    ]) {
      amounts.addAll(RegExp(pattern, caseSensitive: false).allMatches(message));
    }
    final directions = RegExp(
      r'\b(?:debited|debitted|credited|spent|paid|sent|deducted|charged|received|withdrawn|refunded|dr|cr)\b',
      caseSensitive: false,
    ).allMatches(message).toList();
    final candidates = amounts.where((m) {
      final before = message.substring(0, m.start);
      return !RegExp(
        r'(?:av(?:ai)?l(?:able)?\.?\s*bal(?:ance)?|balance|bal)\s*[:=.-]?\s*$',
        caseSensitive: false,
      ).hasMatch(before);
    }).toList();
    // Some debit/credit alerts use a number next to Dr/Cr without a currency.
    if (candidates.isEmpty) {
      for (final pattern in [
        r'\b(?:debited|debitted|credited|dr|cr)\b\s*(?:(?:by|for|with|of)\s*)?[:.-]?\s*' +
            number,
        number + r'\s*(?:dr|cr)\b',
      ]) {
        candidates.addAll(
          RegExp(pattern, caseSensitive: false).allMatches(message),
        );
      }
    }
    int distance(RegExpMatch m) => directions.isEmpty
        ? m.start
        : directions
              .map((d) {
                if (m.end <= d.start) return d.start - m.end;
                if (d.end <= m.start) return m.start - d.end;
                return 0;
              })
              .reduce((a, b) => a < b ? a : b);
    candidates.sort((a, b) => distance(a).compareTo(distance(b)));
    for (final candidate in candidates) {
      try {
        return parseMoney(candidate.group(1)!);
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  static String suggest(String? merchant) {
    final v = merchant?.toLowerCase() ?? '';
    const rules = {
      'swiggy': 'food',
      'zomato': 'food',
      'uber': 'transport',
      'ola': 'transport',
      'rapido': 'transport',
      'dmart': 'groceries',
      'bigbasket': 'groceries',
      'amazon': 'shopping',
      'flipkart': 'shopping',
      'netflix': 'subscriptions',
      'spotify': 'subscriptions',
      'indian oil': 'fuel',
      'hp petrol': 'fuel',
      'bpcl': 'fuel',
    };
    for (final r in rules.entries) {
      if (v.contains(r.key)) return r.value;
    }
    return 'other';
  }
}

class SmsParseResult {
  const SmsParseResult({
    required this.amountPaise,
    this.merchant,
    this.suggestedCategoryId,
    required this.transactionType,
    required this.confidence,
    this.reference,
    this.bank = '',
    this.account,
    this.date,
    this.method = 'Other',
    this.cashDirection,
  });
  final int amountPaise, confidence;
  final String? merchant, suggestedCategoryId, reference, account;
  final String transactionType, bank, method;
  final DateTime? date;
  final String? cashDirection;
  Entry toEntry({required String source, required String sourceId}) => Entry(
    amount: amountPaise,
    cashDirection: cashDirection ?? (transactionType == 'credit' ? 'in' : null),
    type: transactionType == 'debit'
        ? 'expense'
        : transactionType == 'credit'
        ? ([
                'salary',
                'interest',
                'bonus',
                'freelancing',
                'business',
                'rental',
              ].contains(suggestedCategoryId)
              ? 'income'
              : 'transfer')
        : transactionType == 'transfer/withdrawal'
        ? 'transfer'
        : transactionType,
    category: suggestedCategoryId ?? 'other',
    merchant: merchant ?? bank,
    date: date,
    method: method,
    bank: bank,
    account: maskAccount(account ?? ''),
    reference: reference ?? '',
    source: source,
    sourceId: sourceId,
    status: 'pending',
    confidence: confidence,
  );
}
