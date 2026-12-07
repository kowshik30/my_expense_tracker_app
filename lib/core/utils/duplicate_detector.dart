import 'dart:convert';

import 'package:crypto/crypto.dart';

class DuplicateDetector {
  static String fingerprint({
    required int amountPaise,
    String? reference,
    String? merchant,
    required DateTime date,
    String? account,
  }) {
    if (reference != null && reference.trim().isNotEmpty) {
      return 'ref:${reference.trim().toLowerCase()}';
    }
    final minute = DateTime(
      date.year,
      date.month,
      date.day,
      date.hour,
      date.minute,
    );
    final normalized =
        '$amountPaise|${(merchant ?? '').toLowerCase()}|${minute.toIso8601String()}|${account ?? ''}';
    return 'fp:${sha1.convert(utf8.encode(normalized))}';
  }
}
