import 'dart:convert';

import 'package:uuid/uuid.dart';

const paymentMethods = [
  'Cash',
  'UPI',
  'Debit card',
  'Credit card',
  'Net banking',
  'Wallet',
  'Other',
];
const defaultCategories = <String, String>{
  'food': 'Food and Dining',
  'groceries': 'Groceries',
  'tea': 'Tea and Snacks',
  'transport': 'Transportation',
  'fuel': 'Fuel',
  'shopping': 'Shopping',
  'rent': 'Rent',
  'electricity': 'Electricity',
  'internet': 'Internet and Mobile',
  'entertainment': 'Entertainment',
  'subscriptions': 'Subscriptions',
  'health': 'Health',
  'education': 'Education',
  'family': 'Family',
  'travel': 'Travel',
  'emi': 'EMI and Loans',
  'insurance': 'Insurance',
  'personal': 'Personal Care',
  'gifts': 'Gifts',
  'investments': 'Investments',
  'other': 'Others',
  'salary': 'Salary',
  'freelancing': 'Freelancing',
  'bonus': 'Bonus',
  'interest': 'Interest',
  'income': 'Other income',
  'business': 'Business income',
  'rental': 'Rental income',
};

const transactionTypes = <String, String>{
  'expense': 'Expense',
  'income': 'Income',
  'refund': 'Refund',
  'cashback': 'Cashback',
  'transfer': 'Internal transfer',
  'investment': 'Investment contribution',
  'redemption': 'Investment redemption',
  'loan_disbursement': 'Loan disbursement',
  'loan_repayment': 'Loan repayment',
  'borrowed': 'Borrowed money',
  'lent': 'Lent money',
  'settlement': 'Settlement',
  'adjustment': 'Balance adjustment',
};

const backedUpPreferenceKeys = {
  'notificationLanguage',
  'notificationPersonality',
  'notificationMix',
  'notificationEmojis',
  'silentMode',
  'quietHoursEnabled',
  'quietStart',
  'quietEnd',
  'urgentDuringQuietHours',
  'repeatedOverspending',
  'groupBudgetAlerts',
  'notificationCooldownMinutes',
  'notificationEventToggles',
  'quickApprovalCategories',
  'hideSensitive',
  'dailyBudgetAlerts',
  'monthlyBudgetAlerts',
  'subscriptionReminders',
  'emiReminders',
  'cooldownReminders',
  'settlementReminders',
  'smartBudgetRecommendations',
  'dailySummary',
  'weeklySummary',
  'monthlySummary',
};

class BudgetCycle {
  BudgetCycle(DateTime at, [int preferredDay = 1]) {
    DateTime boundary(int year, int month) {
      final first = DateTime(year, month);
      return DateTime(
        first.year,
        first.month,
        preferredDay.clamp(1, daysInMonth(first)),
      );
    }

    start = boundary(at.year, at.month);
    if (at.isBefore(start)) start = boundary(at.year, at.month - 1);
    end = boundary(start.year, start.month + 1);
  }
  late final DateTime end;
  late DateTime start;
  String get key => '${dayKey(start)}:${dayKey(end)}';
  bool contains(DateTime date) => !date.isBefore(start) && date.isBefore(end);
  int remainingDays(DateTime at) =>
      end.difference(DateTime(at.year, at.month, at.day)).inDays.clamp(1, 366);
}

DateTime indiaWallTime(DateTime instant) {
  final d = instant.toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime(
    d.year,
    d.month,
    d.day,
    d.hour,
    d.minute,
    d.second,
    d.millisecond,
    d.microsecond,
  );
}

DateTime indiaNow() => indiaWallTime(DateTime.now());
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String monthKey(DateTime d) => dayKey(d).substring(0, 7);
bool sameDay(DateTime a, DateTime b) => dayKey(a) == dayKey(b);
bool sameMonth(DateTime a, DateTime b) => monthKey(a) == monthKey(b);
int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;
int parseMoney(String text) {
  final normalized = text.trim().replaceAll(',', '').replaceAll('₹', '').trim();
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) {
    throw const FormatException(
      'Enter a positive amount with at most two decimal places',
    );
  }
  final parts = normalized.split('.');
  final result =
      int.parse(parts[0]) * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  if (result <= 0 || result > 999999999999) {
    throw const FormatException(
      'Amount must be greater than zero and below ₹10 billion',
    );
  }
  return result;
}

String moneyInput(int amount) =>
    '${amount < 0 ? '-' : ''}${amount.abs() ~/ 100}.${(amount.abs() % 100).toString().padLeft(2, '0')}';
String maskAccount(String account) {
  final clean = account.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  if (account.startsWith('••••') && clean.length <= 4) return '••••$clean';
  return clean.length <= 4 ? clean : '••••${clean.substring(clean.length - 4)}';
}

class Entry {
  Entry({
    String? id,
    required this.amount,
    this.type = 'expense',
    this.category = 'other',
    this.subcategory = '',
    this.merchant = '',
    this.description = '',
    DateTime? date,
    this.method = 'UPI',
    this.account = '',
    this.reference = '',
    this.tags = '',
    this.receipt = '',
    this.taxAmount,
    this.essential = false,
    this.recurring = false,
    this.bank = '',
    this.sourceIds = const [],
    this.source = 'manual',
    this.sourceId = '',
    this.status = 'confirmed',
    this.confidence = 100,
    this.linkedId = '',
    this.regret = '',
    this.deleted = false,
    DateTime? updated,
    DateTime? created,
    this.possibleDuplicate = '',
    this.accountId = '',
    this.toAccountId = '',
    this.classification,
    this.cashDirection,
    this.sources = const [],
  }) : id = id ?? const Uuid().v4(),
       date = date ?? indiaNow(),
       updated = updated ?? DateTime.now().toUtc(),
       created = created ?? DateTime.now().toUtc();
  final String id;
  String accountId, toAccountId;
  String? classification;
  String? cashDirection;
  String get nature =>
      classification ?? (essential ? 'essential' : 'unclassified');
  int amount;
  int? taxAmount;
  String type,
      category,
      subcategory,
      merchant,
      description,
      method,
      account,
      reference,
      tags,
      receipt;
  String source, sourceId, status, linkedId, regret, possibleDuplicate;
  List<String> sources;
  List<String> sourceIds;
  String bank;
  DateTime date, updated, created;
  bool essential, recurring, deleted;
  int confidence;
  bool get confirmed => status == 'confirmed' && !deleted;
  bool get consumption => confirmed && (type == 'expense' || type == 'refund');
  int get spending => consumption ? (type == 'refund' ? -amount : amount) : 0;
  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'type': type,
    'category': category,
    'subcategory': subcategory,
    'merchant': merchant,
    'description': description,
    'date': date.toIso8601String(),
    'method': method,
    'account': maskAccount(account),
    'reference': reference,
    'tags': tags,
    'receipt': receipt,
    if (accountId.isNotEmpty) 'accountId': accountId,
    if (toAccountId.isNotEmpty) 'toAccountId': toAccountId,
    if (classification != null) 'classification': classification,
    if (cashDirection != null) 'cashDirection': cashDirection,
    if (taxAmount != null) 'taxAmount': taxAmount,
    'essential': essential,
    'recurring': recurring,
    'bank': bank,
    'sourceIds': sourceIds,
    'source': source,
    'sourceId': sourceId,
    'status': status,
    'confidence': confidence,
    'linkedId': linkedId,
    'regret': regret,
    'deleted': deleted,
    'updated': updated.toIso8601String(),
    'created': created.toIso8601String(),
    'possibleDuplicate': possibleDuplicate,
    'sources': sources,
  };
  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
    id: j['id'] as String,
    amount: (j['amount'] as num).toInt(),
    type: j['type'] as String? ?? 'expense',
    category: j['category'] as String? ?? 'other',
    subcategory: j['subcategory'] as String? ?? '',
    merchant: j['merchant'] as String? ?? '',
    description: j['description'] as String? ?? '',
    date: DateTime.parse(j['date'] as String),
    method: j['method'] as String? ?? 'Other',
    account: j['account'] as String? ?? '',
    reference: j['reference'] as String? ?? '',
    tags: j['tags'] as String? ?? '',
    receipt: j['receipt'] as String? ?? '',
    accountId: j['accountId'] as String? ?? '',
    toAccountId: j['toAccountId'] as String? ?? '',
    classification: j['classification'] as String?,
    cashDirection: j['cashDirection'] as String?,
    taxAmount: (j['taxAmount'] as num?)?.toInt(),
    essential: j['essential'] as bool? ?? false,
    recurring: j['recurring'] as bool? ?? false,
    bank: j['bank'] as String? ?? '',
    sourceIds: List<String>.from(j['sourceIds'] as List? ?? []),
    source: j['source'] as String? ?? 'manual',
    sourceId: j['sourceId'] as String? ?? '',
    status: j['status'] as String? ?? 'confirmed',
    confidence: (j['confidence'] as num?)?.toInt() ?? 80,
    linkedId: j['linkedId'] as String? ?? '',
    regret: j['regret'] as String? ?? '',
    deleted: j['deleted'] as bool? ?? false,
    updated: DateTime.tryParse(j['updated'] as String? ?? ''),
    created: DateTime.tryParse(j['created'] as String? ?? ''),
    possibleDuplicate: j['possibleDuplicate'] as String? ?? '',
    sources: List<String>.from(j['sources'] as List? ?? []),
  );
  Entry copy() =>
      Entry.fromJson(jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);
}

class BudgetSettings {
  int cycleStartDay = 1;
  bool includeInvestments = false;
  Map<String, int> weeklyCategories = {};
  BudgetCycle cycle(DateTime at) => BudgetCycle(at, cycleStartDay);
  int daily = 100000, monthly = 2000000, weekday = 100000, weekend = 100000;
  List<int> thresholds = [50, 75, 90, 100, 101];
  Map<String, int> months = {}, categories = {};
  int monthLimit(DateTime d) => months[monthKey(d)] ?? monthly;
  int dayLimit(DateTime d) => d.weekday >= 6 ? weekend : weekday;
  Map<String, dynamic> toJson() => {
    'daily': daily,
    'monthly': monthly,
    'weekday': weekday,
    'weekend': weekend,
    'thresholds': thresholds,
    'months': months,
    'categories': categories,
    if (cycleStartDay != 1) 'cycleStartDay': cycleStartDay,
    if (includeInvestments) 'includeInvestments': true,
    if (weeklyCategories.isNotEmpty) 'weeklyCategories': weeklyCategories,
  };
  factory BudgetSettings.fromJson(Map<String, dynamic> j) {
    return BudgetSettings()
      ..cycleStartDay = (j['cycleStartDay'] as int? ?? 1).clamp(1, 31)
      ..includeInvestments = j['includeInvestments'] == true
      ..weeklyCategories = Map<String, int>.from(
        j['weeklyCategories'] as Map? ?? {},
      )
      ..daily = j['daily'] as int? ?? 100000
      ..monthly = j['monthly'] as int? ?? 2000000
      ..weekday = j['weekday'] as int? ?? j['daily'] as int? ?? 100000
      ..weekend = j['weekend'] as int? ?? j['daily'] as int? ?? 100000
      ..thresholds = List<int>.from(
        j['thresholds'] as List? ?? [50, 75, 90, 100, 101],
      )
      ..months = Map<String, int>.from(j['months'] as Map? ?? {})
      ..categories = Map<String, int>.from(j['categories'] as Map? ?? {});
  }
  BudgetSettings();
}

class LedgerStats {
  LedgerStats(this.entries, this.budgets, this.now);
  final List<Entry> entries;
  final BudgetSettings budgets;
  final DateTime now;
  List<Entry> period(DateTime start, DateTime end) => entries
      .where(
        (e) => e.confirmed && !e.date.isBefore(start) && e.date.isBefore(end),
      )
      .toList();
  int spent(Iterable<Entry> list) => list.fold(0, (s, e) => s + e.spending);
  List<Entry> get today =>
      entries.where((e) => e.confirmed && sameDay(e.date, now)).toList();
  List<Entry> get month => entries
      .where(
        (e) => e.confirmed && sameMonth(e.date, now) && !e.date.isAfter(now),
      )
      .toList();
  int get todaySpent => spent(today);
  int get monthlySpent => spent(month);
  int get income =>
      month.where((e) => e.type == 'income').fold(0, (s, e) => s + e.amount);
  int get remaining => budgets.monthLimit(now) - monthlySpent;
  int get recommended =>
      (remaining.clamp(0, 1 << 53) ~/ (daysInMonth(now) - now.day + 1));
  int get projection => (monthlySpent * daysInMonth(now) / now.day).round();
  Map<String, int> categories(Iterable<Entry> rows) {
    final totals = <String, int>{};
    for (final e in rows.where((e) => e.consumption)) {
      totals.update(
        e.category,
        (v) => v + e.spending,
        ifAbsent: () => e.spending,
      );
    }
    return totals;
  }

  int get essential => spent(month.where((e) => e.essential));
  double get savingsRate =>
      income == 0 ? 0 : (income - monthlySpent) / income * 100;
  int get discipline {
    final elapsed =
        List.generate(now.day, (i) => DateTime(now.year, now.month, i + 1))
            .where(
              (d) => entries.any((e) => e.consumption && sameDay(e.date, d)),
            )
            .toList();
    if (elapsed.isEmpty) return 0;
    final within = elapsed
        .where(
          (d) =>
              spent(entries.where((e) => e.confirmed && sameDay(e.date, d))) <=
              budgets.dayLimit(d),
        )
        .length;
    return (100 * within / elapsed.length).round();
  }

  int get streak {
    var count = 0;
    for (var i = 1; i <= 366; i++) {
      final d = DateTime(now.year, now.month, now.day - i);
      if (!entries.any((e) => e.consumption && sameDay(e.date, d))) break;
      if (spent(entries.where((e) => sameDay(e.date, d))) >
          budgets.dayLimit(d)) {
        break;
      }
      count++;
    }
    return count;
  }
}
