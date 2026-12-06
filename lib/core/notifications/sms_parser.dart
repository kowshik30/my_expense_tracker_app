import '../../shared/models/models.dart';

class SmsTransactionParser {
  SmsTransactionParser({this.amountPattern, this.senderRules = const {}});
  final String? amountPattern;
  final Map<String, String> senderRules;
  static final _ref = RegExp(
    r'\b(?:UPI\s*(?:Ref(?:erence)?|Txn(?:\s*ID)?)|UTR|Ref(?:erence)?(?:\s*(?:No|ID))?|Txn(?:\s*(?:No|ID))?)\s*[#:/.-]*\s*([A-Za-z0-9][A-Za-z0-9-]{4,})',
    caseSensitive: false,
  );
  SmsParseResult? parse(
    String message, {
    String sender = '',
    DateTime? receivedAt,
  }) {
    final lower = message.toLowerCase();
    if (RegExp(
      r'\b(otp|one.time.password|failed|unsuccessful|declined|pending|processing|advertisement|offer|balance inquiry)\b',
    ).hasMatch(lower)) {
      return null;
    }
    final match = RegExp(
      amountPattern ?? r'(?:INR|Rs\.?|₹)\s*([0-9][0-9,]*(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(message);
    if (match == null) return null;
    int amount;
    try {
      amount = parseMoney(match.group(1)!);
    } on FormatException {
      return null;
    }
    final withdrawal = RegExp(r'\b(atm|withdrawn|withdrawal)\b')
        .hasMatch(lower);
    final repayment = RegExp(
      r'credit card.*(?:bill|repayment)|(?:bill|repayment).*credit card',
      caseSensitive: false,
    ).hasMatch(lower);
    final transfer = RegExp(
      r'\b(transferred|bank transfer|own account|self transfer)\b',
    ).hasMatch(lower);
    final refund = RegExp(r'\b(refund|refunded|reversal|reversed)\b')
        .hasMatch(lower);
    final debit = RegExp(r'\b(debited|debit|spent|paid|purchase)\b')
        .hasMatch(lower);
    final credit = RegExp(r'\b(credited|credit|received|salary)\b')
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
      r'\b(\d{2})[-/](\d{2})[-/](\d{4})(?:\s+(\d{2}):(\d{2}))?',
    ).firstMatch(message);
    if (dateMatch != null) {
      date = DateTime(
        int.parse(dateMatch[3]!),
        int.parse(dateMatch[2]!),
        int.parse(dateMatch[1]!),
        int.parse(dateMatch[4] ?? '${date.hour}'),
        int.parse(dateMatch[5] ?? '${date.minute}'),
      );
    }
    final type = withdrawal || repayment || transfer
        ? 'transfer/withdrawal'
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
      suggestedCategoryId: suggest(merchant),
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
    );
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
  });
  final int amountPaise, confidence;
  final String? merchant, suggestedCategoryId, reference, account;
  final String transactionType, bank, method;
  final DateTime? date;
  Entry toEntry({required String source, required String sourceId}) => Entry(
    amount: amountPaise,
    type: transactionType == 'debit'
        ? 'expense'
        : transactionType == 'credit'
        ? 'income'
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
