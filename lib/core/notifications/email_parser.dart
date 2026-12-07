import '../../shared/models/models.dart';
import 'sms_parser.dart';

/// Parses only in memory. The caller persists the resulting fields, never the body.
class EmailTransactionParser {
  SmsParseResult? parse({
    required String subject,
    required String body,
    String sender = '',
    DateTime? receivedAt,
  }) {
    final text = '$subject\n$body';
    if (RegExp(
      r'\b(otp|failed|declined|pending|payment due|amount due|pay now)\b',
      caseSensitive: false,
    ).hasMatch(text)) {
      return null;
    }
    final banking = SmsTransactionParser().parse(
      text,
      sender: sender,
      receivedAt: receivedAt,
    );
    if (banking != null) return banking;
    if (!RegExp(
      r'receipt|payment confirmation|payment successful|order delivered|booking confirmed|subscription renewed',
      caseSensitive: false,
    ).hasMatch(text)) {
      return null;
    }
    final total = RegExp(
      r'(?:grand\s+total|total\s+(?:paid|amount)|amount\s+paid|total)\s*[:=-]?\s*(?:INR|Rs\.?|₹)\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).allMatches(text).lastOrNull;
    if (total == null) return null;
    int amount;
    try {
      amount = parseMoney(total.group(1)!);
    } on FormatException {
      return null;
    }
    const merchants = [
      'Swiggy',
      'Zomato',
      'Amazon',
      'Flipkart',
      'Netflix',
      'Spotify',
      'Uber',
      'Ola',
      'Rapido',
      'BigBasket',
      'DMart',
      'IRCTC',
      'MakeMyTrip',
    ];
    final merchant =
        merchants
            .where(
              (m) => '$sender $subject $body'.toLowerCase().contains(
                m.toLowerCase(),
              ),
            )
            .firstOrNull ??
        sender.replaceAll(RegExp(r'<[^>]+>'), '').trim();
    final reference = RegExp(
      r'(?:order|booking|payment|transaction)\s*(?:id|reference|number|#)\s*[:#-]?\s*([A-Za-z0-9-]{5,})',
      caseSensitive: false,
    ).firstMatch(text)?.group(1);
    return SmsParseResult(
      amountPaise: amount,
      transactionType: 'debit',
      confidence: 65,
      merchant: merchant,
      suggestedCategoryId: SmsTransactionParser.suggest(merchant),
      reference: reference,
      date: receivedAt ?? indiaNow(),
    );
  }
}
