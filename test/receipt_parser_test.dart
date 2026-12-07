import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/receipts/receipt_parser.dart';
import 'package:my_expense_tracker/shared/models/models.dart';

void main() {
  final parser = ReceiptParser();
  test('tax columns recognized on separate lines remain extractable', () {
    final receipt = parser.parse(
      'TEST SUPERMARKET\nCGST 2.5%\n25.00\nSGST 2.5%\n25.00\nGrand Total\nINR 1050.00',
    );
    expect(receipt.tax, 5000);
    expect(receipt.amount, 105000);
  });
  test(
    'grand total wins over items, subtotal, GST, discount and cash tendered',
    () {
      final r = parser.parse(
        'Fresh Supermarket\nBill No: BILL-123\nDate 06/12/2026\nRice 500.00\nSubtotal Rs.1000.00\nCGST 2% 20.00\nSGST 2% 20.00\nDiscount 50.00\nGrand Total INR 990.00\nCash 1000.00\nChange 10.00',
      );
      expect(r.amount, 99000);
      expect(r.tax, 4000);
      expect(r.number, 'BILL-123');
      expect(r.date, DateTime(2026, 12, 6));
      expect(r.category, 'groceries');
    },
  );
  for (final merchant in [
    'Restaurant Cafe',
    'City Medical Store',
    'Petrol Fuel Station',
    'Shopping Mall',
    'Hotel Stay',
  ]) {
    test('extracts net payable for $merchant', () {
      final r = parser.parse(
        '$merchant\nInvoice # A1234\n06/12/26\nSub Total 100.00\nNet Payable ₹105.00\nUPI',
      );
      expect(r.amount, 10500);
      expect(r.merchant, merchant);
      expect(r.method, 'UPI');
    });
  }
  test('total on the next line and explicit total tax are recognized', () {
    final r = parser.parse(
      'TEST RESTAURANT\nCGST 5.00\nSGST 5.00\nTotal tax 10.00\nGrand Total\nRs.210.00',
    );
    expect(r.amount, 21000);
    expect(r.tax, 1000);
  });
  test(
    'missing totals and conflicting payable amounts are marked uncertain',
    () {
      expect(
        parser
            .parse('Shop\nItem Rs.10.00\nSubtotal 10.00\nTotal items 2')
            .amount,
        isNull,
      );
      expect(
        parser.parse('Shop\nGrand Total 100.00\nNet Payable 120.00').uncertain,
        contains('amount'),
      );
    },
  );
  test('receipt duplicates include SMS/email/manual records without linking blanks', () {
    final draft = parser.parse('Shop\nDate 06/12/2026\nGrand Total 100.00');
    final rows = [
      for (final source in ['sms', 'email', 'manual', 'receipt'])
        Entry(
          amount: 10000,
          merchant: 'Shop',
          date: DateTime(2026, 12, 6),
          source: source,
        ),
    ];
    expect(parser.duplicates(draft, rows).length, 4);
    expect(
      parser.duplicates(const ReceiptDraft(amount: 10000, date: null), rows),
      isEmpty,
    );
  });
}
