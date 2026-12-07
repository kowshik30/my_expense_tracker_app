import 'package:intl/intl.dart';

class Money {
  static final _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static String formatPaise(int paise) => _inr.format(paise / 100);

  static int rupeesToPaise(num rupees) => (rupees * 100).round();

  static double paiseToRupees(int paise) => paise / 100;
}
