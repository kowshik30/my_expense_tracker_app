import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/utils/duplicate_detector.dart';

void main() {
  test('same transaction reference produces a stable fingerprint', () {
    final date = DateTime(2026, 12, 6, 12, 30);
    final sms = DuplicateDetector.fingerprint(
      amountPaise: 35000,
      reference: 'UPI123',
      merchant: 'Swiggy',
      date: date,
    );
    final email = DuplicateDetector.fingerprint(
      amountPaise: 35000,
      reference: 'upi123',
      merchant: 'SWIGGY',
      date: date,
    );
    expect(sms, email);
  });

  test('uncertain amount match uses timestamp and merchant', () {
    final date = DateTime(2026, 12, 6, 12, 30);
    final a = DuplicateDetector.fingerprint(
      amountPaise: 35000,
      merchant: 'Swiggy',
      date: date,
    );
    final b = DuplicateDetector.fingerprint(
      amountPaise: 35000,
      merchant: 'Swiggy',
      date: date,
    );
    expect(a, b);
  });
}
