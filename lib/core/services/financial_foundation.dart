import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../shared/models/models.dart';
import '../../shared/repositories/ledger_store.dart';

const accountTypes = <String, String>{
  'savings': 'Savings bank',
  'current': 'Current bank',
  'cash': 'Cash',
  'credit': 'Credit card',
  'wallet': 'Digital wallet',
  'investment': 'Investment account',
  'other': 'Other',
};

int signedMoney(String input) {
  final clean = input.trim();
  if (clean == '0' || clean == '0.00' || clean.isEmpty) return 0;
  return clean.startsWith('-')
      ? -parseMoney(clean.substring(1))
      : parseMoney(clean);
}

int cashSign(Entry e) => e.cashDirection == 'in'
    ? 1
    : e.cashDirection == 'out'
    ? -1
    : switch (e.type) {
        'income' ||
        'refund' ||
        'cashback' ||
        'redemption' ||
        'loan_disbursement' ||
        'borrowed' => 1,
        'adjustment' => e.method == 'Debit adjustment' ? -1 : 1,
        _ => -1,
      };

class FinancialLedger {
  FinancialLedger(this.store);
  final LedgerStore store;
  List<Map<String, dynamic>> get accounts =>
      store.list('accounts').where((a) => a['deleted'] != true).toList();
  int balance(String id, {DateTime? at}) {
    final account = store.documents['accounts']?[id];
    if (account == null) return 0;
    final start =
        DateTime.tryParse('${account['openingDate']}') ?? DateTime(2000);
    final until = at ?? indiaNow();
    var result = account['openingBalance'] as int? ?? 0;
    for (final e in store.entries.where(
      (e) => e.confirmed && !e.date.isBefore(start) && !e.date.isAfter(until),
    )) {
      if (e.toAccountId == id) result += e.amount;
      if (e.accountId == id) {
        final split = store
            .list('splits')
            .where((s) => s['deleted'] != true && s['entryId'] == e.id)
            .firstOrNull;
        final sign =
            e.toAccountId.isNotEmpty &&
                [
                  'transfer',
                  'investment',
                  'redemption',
                  'settlement',
                ].contains(e.type)
            ? -1
            : cashSign(e);
        result += sign * (split?['cashPaid'] as int? ?? e.amount);
      }
    }
    return result;
  }

  int get cashAndBank => accounts
      .where(
        (a) =>
            ['cash', 'savings', 'current', 'wallet'].contains(a['type']) &&
            a['archived'] != true,
      )
      .fold(0, (s, a) => s + balance(a['id'] as String));
  Future<void> reconcile(String accountId, int actual, DateTime date) async {
    final delta = actual - balance(accountId, at: date);
    if (delta == 0) return;
    await store.save(
      Entry(
        amount: delta.abs(),
        type: 'adjustment',
        accountId: accountId,
        method: delta < 0 ? 'Debit adjustment' : 'Credit adjustment',
        date: date,
        description: 'Manual tracked balance reconciliation',
      ),
    );
  }

  Future<void> transfer(
    String from,
    String to,
    int amount,
    DateTime date,
  ) async {
    if (from == to ||
        !accounts.any((a) => a['id'] == from) ||
        !accounts.any((a) => a['id'] == to)) {
      throw const FormatException('Choose two different tracked accounts');
    }
    await store.save(
      Entry(
        amount: amount,
        type: 'transfer',
        accountId: from,
        toAccountId: to,
        date: date,
        description: 'Transfer between owned accounts',
      ),
    );
  }

  int cycleSpent(DateTime at) {
    final cycle = store.budgets.cycle(at);
    return store.entries
        .where(
          (e) => e.confirmed && cycle.contains(e.date) && !e.date.isAfter(at),
        )
        .fold(
          0,
          (s, e) =>
              s +
              e.spending +
              (store.budgets.includeInvestments && e.type == 'investment'
                  ? e.amount
                  : 0),
        );
  }

  int daySpent(DateTime at) => store.entries
      .where((e) => e.confirmed && sameDay(e.date, at))
      .fold(
        0,
        (s, e) =>
            s +
            e.spending +
            (store.budgets.includeInvestments && e.type == 'investment'
                ? e.amount
                : 0),
      );

  int categorySpent(String category, DateTime at, {bool weekly = false}) {
    final start = weekly
        ? DateTime(at.year, at.month, at.day - at.weekday + 1)
        : store.budgets.cycle(at).start;
    return store.entries
        .where(
          (e) =>
              e.confirmed &&
              e.category == category &&
              !e.date.isBefore(start) &&
              !e.date.isAfter(at),
        )
        .fold(
          0,
          (s, e) =>
              s +
              e.spending +
              (store.budgets.includeInvestments && e.type == 'investment'
                  ? e.amount
                  : 0),
        );
  }

  Future<void> allocate(
    String goalId,
    int amount, {
    bool withdrawal = false,
    String? entryId,
  }) async {
    if (amount <= 0) {
      throw const FormatException('Contribution must be positive');
    }
    final goal = store.documents['goals']?[goalId];
    if (goal == null) throw StateError('Goal no longer exists');
    final accountId = goal['accountId'] as String? ?? '';
    if (!withdrawal && accountId.isNotEmpty) {
      final allocated = store
          .list('goals')
          .where((g) => g['deleted'] != true && g['accountId'] == accountId)
          .fold(0, (s, g) => s + (g['saved'] as int? ?? 0));
      if (allocated + amount > balance(accountId)) {
        throw const FormatException(
          'Linked-account goal allocations exceed the tracked account balance',
        );
      }
    }
    if (withdrawal && amount > (goal['saved'] as int? ?? 0)) {
      throw const FormatException('Withdrawal exceeds the goal allocation');
    }
    if (!withdrawal && entryId != null) {
      final transaction = store.entries
          .where(
            (e) =>
                e.id == entryId &&
                e.confirmed &&
                ['transfer', 'investment'].contains(e.type) &&
                !e.date.isAfter(indiaNow()),
          )
          .firstOrNull;
      if (transaction == null) {
        throw const FormatException(
          'Choose a confirmed savings transfer or investment contribution',
        );
      }
      if (accountId.isNotEmpty && transaction.toAccountId != accountId) {
        throw const FormatException(
          'Choose a contribution into the goal’s linked account',
        );
      }
      final allocated = store
          .list('savingsContributions')
          .where((c) => c['deleted'] != true && c['entryId'] == entryId)
          .fold<int>(
            0,
            (s, c) =>
                s + (c['withdrawal'] == true ? -1 : 1) * (c['amount'] as int),
          );
      if (allocated + amount > transaction.amount) {
        throw const FormatException(
          'This transaction is already allocated to savings goals',
        );
      }
    }
    final saved =
        (goal['saved'] as int? ?? 0) + (withdrawal ? -amount : amount);
    final historical = store
        .list('savingsContributions')
        .where((c) => c['goalId'] == goalId && c['deleted'] != true)
        .fold<int>(
          0,
          (s, c) =>
              s + (c['withdrawal'] == true ? -1 : 1) * (c['amount'] as int),
        );
    final opening =
        goal['openingSaved'] ?? (goal['saved'] as int? ?? 0) - historical;
    await store.db.transaction(() async {
      await store.put('savingsContributions', const Uuid().v4(), {
        'goalId': goalId,
        'name': goal['name'],
        'amount': amount,
        'withdrawal': withdrawal,
        'entryId': entryId,
        'actual': entryId != null,
        'date': indiaNow().toIso8601String(),
      });
      await store.put('goals', goalId, {
        ...goal,
        'openingSaved': opening,
        'saved': saved,
        'status': saved >= (goal['target'] as int)
            ? 'completed'
            : goal['status'] == 'completed'
            ? 'active'
            : goal['status'] ?? 'active',
      });
    });
  }

  Map<String, dynamic> goalProgress(Map<String, dynamic> goal, {DateTime? at}) {
    final now = at ?? indiaNow(),
        target = goal['target'] as int,
        saved = goal['saved'] as int? ?? 0;
    final remaining = math.max(0, target - saved);
    final days = DateTime.parse(goal['date'] as String)
        .difference(now)
        .inDays
        .clamp(1, 36500);
    final history = store
        .list('savingsContributions')
        .where((c) => c['goalId'] == goal['id'] && c['deleted'] != true)
        .toList();
    final positive = history.fold(
      0,
      (s, c) => s + (c['withdrawal'] == true ? -1 : 1) * (c['amount'] as int),
    );
    final oldest =
        history.map((c) => DateTime.parse(c['date'] as String)).toList()
          ..sort();
    final elapsed = oldest.isEmpty ? 0 : now.difference(oldest.first).inDays;
    return {
      'remaining': remaining,
      'weekly': (remaining * 7 + days - 1) ~/ days,
      'monthly': (remaining * 30 + days - 1) ~/ days,
      'estimatedCompletion': elapsed >= 7 && positive > 0
          ? dayKey(
              now.add(Duration(days: (remaining * elapsed / positive).ceil())),
            )
          : null,
    };
  }
}

class SpendingAnalysis {
  SpendingAnalysis(this.store, {DateTime? at}) : now = at ?? indiaNow();
  final LedgerStore store;
  final DateTime now;
  List<Entry> rows(DateTime start, DateTime end) => store.entries
      .where(
        (e) => e.confirmed && !e.date.isBefore(start) && e.date.isBefore(end),
      )
      .toList();
  int spending(DateTime start, DateTime end) =>
      rows(start, end).fold(0, (s, e) => s + e.spending);
  List<String> insights() {
    final today = DateTime(now.year, now.month, now.day),
        end = today.add(const Duration(days: 1));
    final week = today.subtract(Duration(days: today.weekday - 1));
    final month = DateTime(now.year, now.month),
        previous = DateTime(now.year, now.month - 1);
    final equivalent = DateTime(
      previous.year,
      previous.month,
      math.min(now.day, daysInMonth(previous)) + 1,
    );
    final current = rows(month, end), prior = rows(previous, equivalent);
    String money(int n) => 'Rs. ${moneyInput(n)}';
    final output = <String>[
      'Today ${money(spending(today, end))}; yesterday ${money(spending(today.subtract(const Duration(days: 1)), today))}.',
      'This week so far ${money(spending(week, end))}; equivalent previous week ${money(spending(week.subtract(const Duration(days: 7)), end.subtract(const Duration(days: 7))))}.',
      'Month to date ${money(spending(month, end))}; equivalent prior-month period ${money(spending(previous, equivalent))}.',
    ];
    final categories = <String, int>{},
        old = <String, int>{},
        merchants = <String, int>{};
    for (final e in current) {
      categories.update(
        e.category,
        (v) => v + e.spending,
        ifAbsent: () => e.spending,
      );
      if (e.type == 'expense' && e.merchant.isNotEmpty) {
        merchants.update(e.merchant, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    for (final e in prior) {
      old.update(e.category, (v) => v + e.spending, ifAbsent: () => e.spending);
    }
    for (final c in categories.entries.where((c) => c.value > 0)) {
      final before = old[c.key] ?? 0;
      output.add(
        '${store.categories[c.key] ?? c.key}: ${money(c.value)}${before > 0 ? '; ${((c.value - before) * 100 / before).toStringAsFixed(1)}% change versus equivalent prior period' : ''}.',
      );
    }
    for (final m in merchants.entries.where((m) => m.value >= 3)) {
      output.add('${m.key}: ${m.value} purchases this month.');
    }
    for (final nature in ['essential', 'non-essential', 'unclassified']) {
      output.add(
        '$nature: ${money(current.where((e) => e.nature == nature).fold(0, (s, e) => s + e.spending))}.',
      );
    }
    final recordedDays = current
        .where((e) => e.consumption)
        .map((e) => dayKey(e.date))
        .toSet();
    final weekend = current
        .where((e) => e.consumption && e.date.weekday >= 6)
        .toList();
    final weekday = current
        .where((e) => e.consumption && e.date.weekday < 6)
        .toList();
    final weekendDates = weekend.map((e) => dayKey(e.date)).toSet().length,
        weekdayDates = weekday.map((e) => dayKey(e.date)).toSet().length;
    if (weekendDates > 0 && weekdayDates > 0) {
      output.add(
        'Average per recorded spending day: weekend ${money(weekend.fold(0, (s, e) => s + e.spending) ~/ weekendDates)}, weekday ${money(weekday.fold(0, (s, e) => s + e.spending) ~/ weekdayDates)}. Blank dates are excluded.',
      );
    }
    for (final category in categories.keys) {
      final samples =
          current
              .where((e) => e.type == 'expense' && e.category == category)
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
      if (samples.length < 8) continue;
      final history =
          samples.take(samples.length - 1).map((e) => e.amount).toList()
            ..sort();
      final median = history[history.length ~/ 2];
      final latest = samples.last;
      if (latest.amount >= median * 3) {
        output.add(
          'Unusual recorded purchase: ${latest.merchant.isEmpty ? 'Merchant not recorded' : latest.merchant} ${money(latest.amount)}, at least three times the previous ${store.categories[category] ?? category} median of ${money(median)}. This is a pattern flag, not a fraud finding.',
        );
      }
    }
    if (recordedDays.length >= 7 && now.day >= 7) {
      final spent = spending(month, end);
      output.add(
        'Estimated month-end consumption: ${money((spent * daysInMonth(now) / now.day).round())}. Based on recorded pace; future transactions may differ.',
      );
    } else {
      output.add(
        'Record spending on at least seven dates before using a month-end projection.',
      );
    }
    return output;
  }
}
