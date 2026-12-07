import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/notifications/sms_parser.dart';

void main() {
  final parser = SmsTransactionParser();
  test('Canara Dr alert extracts the transaction instead of its balance', () {
    final result = parser.parse(
      'Dear Customer, Acct XXXX1234 Dr. INR 1.00 on 06/12/26 to TEST USER; UPI: 111111111111; Bal INR 327.44.Not you?SMS BLOCKUPI to 9000000000-CanaraBank',
      receivedAt: DateTime(2026, 12, 7, 9),
    );
    expect(result?.transactionType, 'debit');
    expect(result?.amountPaise, 100);
    expect(result?.merchant, 'TEST USER');
    expect(result?.reference, '111111111111');
    expect(result?.bank, 'Canara');
    expect(result?.date, DateTime(2026, 12, 6, 9));
    expect(result?.toEntry(source: 'sms', sourceId: 'canara').type, 'expense');
  });
  test('HDFC multiline Sent alert is a debit with merchant and reference', () {
    final result = parser.parse(
      'Sent Rs.1.00\nFrom HDFC Bank A/C *1234\nTo TEST USER\nOn 06/12/26\nRef 222222222222\nNot You?\nCall 9000000000/SMS BLOCK UPI to 9000000000',
    );
    expect(result?.transactionType, 'debit');
    expect(result?.amountPaise, 100);
    expect(result?.merchant, 'TEST USER');
    expect(result?.reference, '222222222222');
    expect(result?.bank, 'HDFC');
    expect(result?.toEntry(source: 'sms', sourceId: 'hdfc').type, 'expense');
  });
  for (final message in [
    'A/c XX1234 debited by Rs: 350.50 to SHOP Ref 123456',
    'INR.350.50 deducted from account XX1234 at SHOP',
    'Rs.350.50 sent to SHOP from A/c XX1234',
    'A/c XX1234 Dr Rs.350.50 at SHOP. Avl Bal Rs.9,000.00',
    'A/c XX1234 debited 350.50 INR at SHOP',
    'A/c XX1234 debited by 350.50 at SHOP',
    'A/c XX1234 debited by 350.50 at SHOP. Avl Bal Rs.9,000.00',
    'A/c XX1234: 350.50 Dr at SHOP',
    'Re.350.50 charged at SHOP using your debit card',
    'Rs.350.50 debited at SHOP. Never share your OTP or PIN.',
    'Avl Bal Rs.9,000.00. Rs.350.50 has been debited at SHOP',
  ]) {
    test('detects debit: $message', () {
      final result = parser.parse(message);
      expect(result?.amountPaise, 35050);
      expect(result?.transactionType, 'debit');
      expect(result?.toEntry(source: 'sms', sourceId: 'debit').type, 'expense');
    });
  }
  for (final message in [
    'A/c XX1234 credited Rs: 1,250.00 from TEST. Avl Bal Rs.9,000',
    'A/c XX1234 Cr INR.1,250.00 from TEST',
    'A/c XX1234 credited by 1250.00 from TEST',
  ]) {
    test('detects credit: $message', () {
      final result = parser.parse(message);
      expect(result?.amountPaise, 125000);
      expect(
        result?.toEntry(source: 'sms', sourceId: 'credit').type,
        'transfer',
      );
    });
  }
  test(
    'a credit-only custom amount rule still allows ordinary debit alerts',
    () {
      final custom = SmsTransactionParser(amountPattern: r'credited Rs\.(\d+)');
      expect(custom.parse('Rs.350.50 debited at SHOP')?.amountPaise, 35050);
      expect(
        SmsTransactionParser(amountPattern: '[')
            .parse('INR 350.50 debited at SHOP')
            ?.amountPaise,
        35050,
      );
    },
  );

  test('parses HDFC-style debit and normalizes rupees', () {
    final result = parser.parse(
      'HDFC Bank: INR 350.50 debited at SWIGGY UPI Ref: 123456',
    );
    expect(result?.amountPaise, 35050);
    expect(result?.transactionType, 'debit');
  });

  for (final sample in <(String, String, String)>[
    ('Rs. 50000 credited as salary to A/c XX1234', 'income', 'in'),
    ('Rs. 50 credited as cashback to A/c XX1234', 'cashback', 'in'),
    (
      'Rs. 5000 credited as loan disbursement to A/c XX1234',
      'loan_disbursement',
      'in',
    ),
    (
      'Rs. 500 debited for loan repayment from A/c XX1234',
      'loan_repayment',
      'out',
    ),
    (
      'Rs. 500 debited for mutual fund SIP from A/c XX1234',
      'investment',
      'out',
    ),
    (
      'Rs. 500 credited as investment redemption to A/c XX1234',
      'redemption',
      'in',
    ),
  ]) {
    test('classifies financial alert: ${sample.$2}', () {
      final entry = parser
          .parse(sample.$1)!
          .toEntry(source: 'sms', sourceId: sample.$2);
      expect(entry.type, sample.$2);
      expect(entry.cashDirection, sample.$3);
      expect(entry.status, 'pending');
    });
  }

  test('ignores OTP and failed payment messages', () {
    expect(parser.parse('Your OTP is 123456'), isNull);
    expect(parser.parse('Rs. 500 payment failed for Zomato'), isNull);
  });

  test('recognizes ATM cash withdrawal without expense classification', () {
    final result = parser.parse('Rs. 2,000 withdrawn at ATM from A/c xx1234');
    expect(result?.transactionType, 'transfer/withdrawal');
  });
}
