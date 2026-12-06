import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/notifications/sms_parser.dart';

void main() {
  final parser = SmsTransactionParser();

  test('parses HDFC-style debit and normalizes rupees', () {
    final result = parser.parse(
      'HDFC Bank: INR 350.50 debited at SWIGGY UPI Ref: 123456',
    );
    expect(result?.amountPaise, 35050);
    expect(result?.transactionType, 'debit');
  });

  test('ignores OTP and failed payment messages', () {
    expect(parser.parse('Your OTP is 123456'), isNull);
    expect(parser.parse('Rs. 500 payment failed for Zomato'), isNull);
  });

  test('recognizes ATM cash withdrawal without expense classification', () {
    final result = parser.parse('Rs. 2,000 withdrawn at ATM from A/c xx1234');
    expect(result?.transactionType, 'transfer/withdrawal');
  });
}
