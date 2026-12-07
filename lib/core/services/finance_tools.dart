import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../shared/models/models.dart';
import '../../shared/repositories/ledger_store.dart';
import 'financial_foundation.dart';

const featureSheets = <String, String>{
  'splits': 'Split Expenses',
  'settlements': 'Settlements',
  'contacts': 'Contacts',
  'wishlist': 'Wishlist',
  'avoided': 'Avoided Spending',
  'dailyBudgets': 'Daily Budget History',
  'noSpend': 'No Spend Days',
  'recurringPayments': 'Recurring Payments',
  'accounts': 'Accounts',
  'savingsContributions': 'Savings Contributions',
  'merchantRules': 'Merchant Rules',
  'expenseTemplates': 'Expense Templates',
  'refundPlans': 'Refund Plans',
  'preferences': 'User Preferences',
};

DateTime recurrenceDate(
  Map<String, dynamic> record,
  DateTime date, {
  int steps = 1,
}) {
  final frequency = record['frequency'];
  if (frequency == 'weekly' || frequency == 'custom') {
    return date.add(
      Duration(
        days:
            (frequency == 'weekly' ? 7 : (record['customDays'] as int? ?? 30))
                .clamp(1, 3650) *
            steps,
      ),
    );
  }
  final months = switch (frequency) {
    'quarterly' => 3,
    'half-yearly' => 6,
    'annual' || 'yearly' => 12,
    _ => 1,
  };
  final first = DateTime(date.year, date.month + months * steps);
  final anchor =
      record['anchorDay'] as int? ??
      DateTime.tryParse('${record['start']}')?.day ??
      date.day;
  return DateTime(first.year, first.month, anchor.clamp(1, daysInMonth(first)));
}

List<DateTime> occurrences(
  Map<String, dynamic> r,
  DateTime from,
  DateTime until,
) {
  if (r['status'] != 'active' || r['deleted'] == true) return [];
  var date = DateTime.tryParse('${r['next']}');
  if (date == null) return [];
  final end = DateTime.tryParse('${r['end']}');
  final result = <DateTime>[];
  for (var i = 0; i < 2000 && date!.isBefore(until); i++) {
    if (end != null && date.isAfter(end)) break;
    if (!date.isBefore(from)) result.add(date);
    date = recurrenceDate(r, date);
  }
  return result;
}

int annualCost(Map<String, dynamic> r) =>
    ((r['amount'] as int? ?? 0) *
            switch (r['frequency']) {
              'weekly' => 365 / 7,
              'quarterly' => 4,
              'half-yearly' => 2,
              'annual' || 'yearly' => 1,
              'custom' => 365 / (r['customDays'] as int? ?? 30).clamp(1, 3650),
              _ => 12,
            })
        .round();

class SmartBudget {
  SmartBudget(this.store, {DateTime? at}) : now = at ?? indiaNow();
  final LedgerStore store;
  final DateTime now;
  LedgerStats get stats => store.stats(now);
  BudgetCycle get cycle => store.budgets.cycle(now);
  int get days => cycle.remainingDays(now);
  int get remaining => math.max(
    0,
    store.budgets.monthLimit(cycle.start) -
        FinancialLedger(store).cycleSpent(now),
  );
  bool paymentMatches(Map<String, dynamic> r, Entry e, DateTime due) {
    if (!e.confirmed ||
        ![
          'expense',
          'loan_repayment',
          'investment',
          'transfer',
        ].contains(e.type) ||
        (e.type == 'transfer' && r['kind'] != 'credit-card') ||
        e.date.difference(due).inDays.abs() > 3) {
      return false;
    }
    return e.amount == r['amount'] &&
        (e.tags.contains('recurring:${r['id']}') ||
            e.merchant.trim().toLowerCase() ==
                '${r['name']}'.trim().toLowerCase());
  }

  int get reserved => _reserved(false);
  int get essentialReserved => _reserved(true);
  int _reserved(bool essentialOnly) {
    var total = 0;
    final used = <String>{};
    for (final r
        in store
            .list('recurring')
            .where(
              (r) =>
                  (!essentialOnly || r['essential'] == true) &&
                  r['kind'] != 'credit-card',
            )) {
      final start = DateTime(now.year, now.month, now.day);
      final next = DateTime.tryParse('${r['next']}');
      final from = next != null && next.isBefore(start) ? next : start;
      for (final due in occurrences(r, from, cycle.end)) {
        final matching = store.entries
            .where((e) => paymentMatches(r, e, due))
            .firstOrNull;
        if (matching == null) {
          total += r['amount'] as int;
        } else if (matching.date.isAfter(now)) {
          total += matching.amount;
          used.add(matching.id);
        }
      }
    }
    for (final e in store.entries.where(
      (e) =>
          e.confirmed &&
          e.type == 'expense' &&
          e.essential &&
          cycle.contains(e.date) &&
          e.date.isAfter(now) &&
          !used.contains(e.id),
    )) {
      total += e.amount;
    }
    return total;
  }

  int get available => math.max(0, remaining - reserved);
  int get recommended => available ~/ days;
  int get configured => store.budgets.dayLimit(now);
  int get spentToday => FinancialLedger(store).daySpent(now);
  int get effective =>
      store.settings['adaptiveBudget'] == true ? recommended : configured;
}

class PurchaseImpact {
  PurchaseImpact(SmartBudget budget, this.amount)
    : remaining = budget.remaining,
      reserved = budget.reserved,
      days = budget.days,
      beforeDaily = budget.recommended,
      dailyRemaining = math.max(0, budget.effective - budget.spentToday);
  final int amount, remaining, reserved, days, beforeDaily, dailyRemaining;
  int get after => remaining - amount;
  int get afterDaily => math.max(0, after - reserved) ~/ days;
  double get percentage => remaining <= 0 ? 100 : amount * 100 / remaining;
  String get level => after < reserved || amount > remaining
      ? 'red'
      : amount > dailyRemaining ||
            percentage >= 25 ||
            afterDaily * 4 < beforeDaily * 3
      ? 'orange'
      : 'green';
  String get message => switch (level) {
    'green' => 'Paravala da, budget-kulla dhaan irukku!',
    'orange' => 'Cart-la podu, konjam yosichitu vaangu!',
    _ => 'Indha purchase-a adutha maasam paathukalam!',
  };
}

class CalendarSummary {
  CalendarSummary(this.store, this.month, {DateTime? at})
    : now = at ?? indiaNow();
  final LedgerStore store;
  final DateTime month, now;
  late final Map<String, List<Entry>> _byDate = _index();
  Map<String, List<Entry>> _index() {
    final result = <String, List<Entry>>{};
    for (final e in store.entries.where(
      (e) => e.confirmed && sameMonth(e.date, month),
    )) {
      (result[dayKey(e.date)] ??= []).add(e);
    }
    return result;
  }

  List<Entry> on(DateTime date) => _byDate[dayKey(date)] ?? const [];
  int spent(DateTime date) => on(date).fold(0, (s, e) => s + e.spending);
  int limit(DateTime date) =>
      store.documents['dailyBudgets']?[dayKey(date)]?['limit'] as int? ??
      store.budgets.dayLimit(date);
  int get elapsed => sameMonth(month, now)
      ? now.day
      : month.isAfter(now)
      ? 0
      : daysInMonth(month);
  List<DateTime> get dates =>
      List.generate(elapsed, (i) => DateTime(month.year, month.month, i + 1));
  int get recorded =>
      dates.where((d) => on(d).any((e) => e.consumption)).length;
  int get unrecorded => elapsed - recorded;
  int get overspending => dates.where((d) => spent(d) > limit(d)).length;
  int get underBudget => dates
      .where((d) => on(d).any((e) => e.consumption) && spent(d) <= limit(d))
      .length;
  int get average =>
      elapsed == 0 ? 0 : dates.fold(0, (s, d) => s + spent(d)) ~/ elapsed;
  int get noSpendStreak {
    var best = 0, current = 0;
    for (final d in dates) {
      current =
          store.documents['noSpend']?[dayKey(d)]?['deleted'] == false &&
              !on(d).any((e) => e.consumption)
          ? current + 1
          : 0;
      best = math.max(best, current);
    }
    return best;
  }

  DateTime? get highest => recorded == 0
      ? null
      : (dates.where((d) => on(d).any((e) => e.consumption)).toList()
              ..sort((a, b) => spent(b).compareTo(spent(a))))
            .first;
  int get streak {
    var best = 0, current = 0;
    for (final d in dates) {
      final recorded =
          on(d).any((e) => e.consumption) ||
          store.documents['noSpend']?[dayKey(d)]?['deleted'] == false;
      current = recorded && spent(d) <= limit(d) ? current + 1 : 0;
      best = math.max(best, current);
    }
    return best;
  }
}

/// Integer allocation preserves every paise, including equal/percentage remainders.
List<int> splitAmounts(int total, List<int> weights) {
  if (total <= 0 ||
      weights.isEmpty ||
      weights.any((w) => w < 0) ||
      weights.fold<int>(0, (a, b) => a + b) <= 0) {
    throw const FormatException('Enter a positive total and valid shares');
  }
  final sum = weights.fold<BigInt>(BigInt.zero, (a, b) => a + BigInt.from(b));
  final products = weights
      .map((w) => BigInt.from(total) * BigInt.from(w))
      .toList();
  final amounts = products.map((p) => (p ~/ sum).toInt()).toList();
  final order = List.generate(weights.length, (i) => i)
    ..sort((a, b) => (products[b] % sum).compareTo(products[a] % sum));
  final remainder = total - amounts.fold<int>(0, (a, b) => a + b);
  for (var i = 0; i < remainder; i++) {
    amounts[order[i]]++;
  }
  return amounts;
}

class FinanceActions {
  FinanceActions(this.store);
  final LedgerStore store;
  Future<void> delete(String kind, Map<String, dynamic> record) async {
    await store.db.transaction(() async {
      if (kind == 'settlements') {
        final entry = store.entries
            .where((e) => e.id == record['entryId'])
            .firstOrNull;
        if (entry != null) await store.deleteEntry(entry);
      }
      await store.put(kind, record['id'] as String, {
        ...record,
        'deleted': true,
      });
    });
  }

  int settled(String splitId, String contact) => store
      .list('settlements')
      .where(
        (r) =>
            r['deleted'] != true &&
            r['splitId'] == splitId &&
            r['contact'] == contact,
      )
      .fold(0, (s, r) => s + (r['amount'] as int));
  int outstanding(Map<String, dynamic> split, String contact) {
    final balances = Map<String, dynamic>.from(split['balances'] as Map? ?? {});
    final original = balances[contact] as int? ?? 0;
    final left = math.max(
      0,
      original.abs() - settled(split['id'] as String, contact),
    );
    return original < 0 ? -left : left;
  }

  Map<String, int> get balances {
    final result = <String, int>{};
    for (final s in store.list('splits').where((r) => r['deleted'] != true)) {
      for (final c in (s['balances'] as Map).keys.cast<String>()) {
        result[c] = (result[c] ?? 0) + outstanding(s, c);
      }
    }
    return result;
  }

  Future<void> settle(
    Map<String, dynamic> split,
    String contact,
    int amount, {
    String accountId = '',
  }) async {
    await store.db.transaction(() async {
      await store.reload();
      final current = store.documents['splits']?[split['id']];
      if (current == null ||
          current['deleted'] == true ||
          amount <= 0 ||
          amount > outstanding(current, contact).abs()) {
        throw const FormatException(
          'Settlement exceeds the outstanding balance',
        );
      }
      final entry = Entry(
        amount: amount,
        type: 'settlement',
        accountId: accountId,
        cashDirection: outstanding(current, contact) > 0 ? 'in' : 'out',
        merchant:
            '${store.documents['contacts']?[contact]?['name'] ?? 'Contact'}',
        linkedId: split['id'] as String,
      );
      await store.save(entry);
      await store.put('settlements', const Uuid().v4(), {
        'splitId': split['id'],
        'contact': contact,
        'entryId': entry.id,
        'amount': amount,
        'direction': outstanding(current, contact) > 0 ? 'received' : 'paid',
        'date': indiaNow().toIso8601String(),
      });
    });
  }

  Future<String> createSplit({
    required String name,
    required int total,
    required List<String> participants,
    required List<int> shares,
    required String payer,
    String category = 'food',
    String? existingEntry,
    String? existingSplit,
  }) async {
    if (total <= 0 ||
        participants.length != shares.length ||
        participants.toSet().length != participants.length ||
        !participants.contains('me') ||
        !participants.contains(payer) ||
        shares.fold<int>(0, (a, b) => a + b) != total ||
        shares.any((v) => v < 0)) {
      throw const FormatException(
        'Shares must total the bill and include Me and the payer',
      );
    }
    final id = existingSplit ?? const Uuid().v4();
    final mine = shares[participants.indexOf('me')];
    final balances = <String, int>{};
    for (var i = 0; i < participants.length; i++) {
      if (participants[i] == 'me') continue;
      balances[participants[i]] = payer == 'me'
          ? shares[i]
          : participants[i] == payer
          ? -mine
          : 0;
    }
    await store.db.transaction(() async {
      if (existingSplit != null) {
        final old = store.documents['splits']?[id];
        if (old == null) throw StateError('Split no longer exists');
        for (final contact in (old['balances'] as Map).keys.cast<String>()) {
          final paid = settled(id, contact),
              before = (old['balances'] as Map)[contact] as int,
              after = balances[contact] ?? 0;
          if (paid > after.abs() || paid > 0 && before.sign != after.sign) {
            throw StateError(
              'Undo incompatible settlements before changing these shares',
            );
          }
        }
      }
      final linked = existingEntry == null
          ? null
          : store.entries.where((e) => e.id == existingEntry).firstOrNull;
      if (linked != null &&
          store
              .list('splits')
              .any(
                (s) =>
                    s['id'] != id &&
                    s['entryId'] == linked.id &&
                    s['deleted'] != true,
              )) {
        throw StateError('This expense is already split');
      }
      final entry =
          linked?.copy() ??
          Entry(
            amount: mine > 0 ? mine : total,
            merchant: name,
            category: category,
          );
      final fullTax = existingSplit == null
          ? linked?.taxAmount
          : store.documents['splits']?[id]?['taxTotal'] as int?;
      entry.amount = mine > 0 ? mine : total;
      if (fullTax != null) {
        entry.taxAmount =
            (BigInt.from(fullTax) * BigInt.from(mine) ~/ BigInt.from(total))
                .toInt();
      }
      entry.type = mine > 0
          ? (category == 'investments' ? 'investment' : 'expense')
          : 'transfer';
      entry.merchant = name;
      entry.category = category;
      entry.tags =
          '${entry.tags.replaceAll(RegExp(r'\bsplit:[^\s]+'), '').trim()} split:$id';
      await store.save(entry);
      await store.put('splits', id, {
        'name': name,
        'amount': total,
        'personal': mine,
        'category': category,
        'taxTotal': ?fullTax,
        'cashPaid': payer == 'me' ? total : 0,
        'participants': participants,
        'shares': shares,
        'payer': payer,
        'balances': balances,
        'entryId': entry.id,
        'date': entry.date.toIso8601String(),
      });
    });
    return id;
  }

  Future<void> deleteSplit(Map<String, dynamic> split) async {
    await store.db.transaction(() async {
      for (final settlement
          in store
              .list('settlements')
              .where((r) => r['splitId'] == split['id'])
              .toList()) {
        await delete('settlements', settlement);
      }
      final entry = store.entries
          .where((e) => e.id == split['entryId'])
          .firstOrNull;
      await delete('splits', split);
      if (entry != null) await store.deleteEntry(entry);
    });
  }

  Future<void> loan(
    String contact,
    int amount, {
    required bool lent,
    DateTime? dueDate,
    String accountId = '',
  }) async {
    if (contact.isEmpty || amount <= 0) {
      throw const FormatException('Choose a contact and positive amount');
    }
    final id = const Uuid().v4();
    final entry = Entry(
      amount: amount,
      type: lent ? 'lent' : 'borrowed',
      accountId: accountId,
      linkedId: id,
      merchant:
          '${store.documents['contacts']?[contact]?['name'] ?? 'Contact'}',
    );
    await store.db.transaction(() async {
      await store.save(entry);
      await store.put('splits', id, {
        'name': lent ? 'Money lent' : 'Money borrowed',
        'amount': amount,
        'personal': 0,
        'cashPaid': lent ? amount : 0,
        'balances': {contact: lent ? amount : -amount},
        'date': indiaNow().toIso8601String(),
        'kind': lent ? 'lent' : 'borrowed',
        'entryId': entry.id,
        if (dueDate != null) 'dueDate': dayKey(dueDate),
      });
    });
  }

  Future<void> skip(Map<String, dynamic> item) async {
    if (item['status'] == 'purchased') {
      throw StateError('A purchased item cannot become avoided spending');
    }
    await store.db.transaction(() async {
      if (store.documents['avoided']?.containsKey(item['id']) == true) return;
      await store.put('wishlist', item['id'] as String, {
        ...item,
        'status': 'skipped',
      });
      await store.put('avoided', item['id'] as String, {
        'name': item['name'],
        'amount': item['amount'],
        'category': item['category'],
        'date': indiaNow().toIso8601String(),
      });
    });
  }

  int cashFlow(DateTime start, DateTime end) {
    bool within(DateTime date) => !date.isBefore(start) && date.isBefore(end);
    var net = 0;
    for (final e in store.entries.where((e) => e.confirmed && within(e.date))) {
      if ([
        'income',
        'refund',
        'cashback',
        'redemption',
        'loan_disbursement',
        'borrowed',
      ].contains(e.type)) {
        net += e.amount;
      }
      if ([
        'expense',
        'investment',
        'loan_repayment',
        'lent',
      ].contains(e.type)) {
        net -= e.amount;
      }
      if (e.type == 'settlement') net += cashSign(e) * e.amount;
    }
    for (final s
        in store
            .list('splits')
            .where(
              (r) =>
                  r['deleted'] != true &&
                  within(DateTime.parse(r['date'] as String)),
            )) {
      if (['lent', 'borrowed'].contains(s['kind']) && s['entryId'] != null) {
        continue;
      }
      net += s['kind'] == 'borrowed'
          ? s['amount'] as int
          : (s['personal'] as int? ?? 0) - (s['cashPaid'] as int? ?? 0);
    }
    for (final s
        in store
            .list('settlements')
            .where(
              (r) =>
                  r['deleted'] != true &&
                  within(DateTime.parse(r['date'] as String)),
            )) {
      if (s['entryId'] == null) {
        net += (s['direction'] == 'received' ? 1 : -1) * (s['amount'] as int);
      }
    }
    return net;
  }

  Future<bool> matchRecurring(Entry payment) async {
    if (store
        .list('recurringPayments')
        .any((r) => r['entryId'] == payment.id)) {
      return false;
    }
    for (final bill
        in store
            .list('recurring')
            .where((r) => r['status'] == 'active' && r['deleted'] != true)) {
      final due = DateTime.tryParse('${bill['next']}');
      if (due != null &&
          SmartBudget(store).paymentMatches(bill, payment, due)) {
        await confirmRecurring(bill, payment);
        return true;
      }
    }
    return false;
  }

  Future<void> confirmRecurring(Map<String, dynamic> r, Entry payment) async {
    final next = DateTime.parse(r['next'] as String);
    final key = '${r['id']}:${dayKey(next)}';
    if (store.documents['recurringPayments']?.containsKey(key) == true) return;
    if (store
        .list('recurringPayments')
        .any((p) => p['entryId'] == payment.id)) {
      throw StateError('This payment is already matched to a recurring bill');
    }
    if (!payment.confirmed ||
        ![
          'expense',
          'loan_repayment',
          'investment',
          'transfer',
        ].contains(payment.type) ||
        payment.amount != r['amount']) {
      throw StateError('Confirm the matching payment first');
    }
    await store.db.transaction(() async {
      await store.put('recurringPayments', key, {
        'recurringId': r['id'],
        'entryId': payment.id,
        'date': dayKey(next),
      });
      final matched = payment.copy()..recurring = true;
      await store.save(matched, fromCloud: true);
      final paid = (r['paidInstallments'] as int? ?? 0) + 1;
      final count = r['installments'] as int?;
      final due = recurrenceDate(r, next);
      final end = DateTime.tryParse('${r['end']}');
      await store.put('recurring', r['id'] as String, {
        ...r,
        'next': dayKey(due),
        'paidInstallments': paid,
        'status':
            count != null && paid >= count || end != null && due.isAfter(end)
            ? 'completed'
            : 'active',
      });
    });
  }
}
