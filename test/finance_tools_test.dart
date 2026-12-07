import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/finance_tools.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  late LedgerStore store;
  final now = DateTime(2026, 12, 17, 12);
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
  });
  tearDown(() => store.dispose());
  test('smart recommendations reserve non-essential recurring commitments separately from essential bills', () async {
    await store.put('recurring', 'ott', {
      'name': 'OTT',
      'amount': 29900,
      'next': '2026-12-20',
      'frequency': 'monthly',
      'essential': false,
      'status': 'active',
    });
    final budget = SmartBudget(store, at: now);
    expect(budget.reserved, 29900);
    expect(budget.essentialReserved, 0);
  });
  test('large split weights preserve all paise without intermediate integer overflow', () {
    final result = splitAmounts(900000000000, [800000000000, 400000000000]);
    expect(result, [600000000000, 300000000000]);
  });
  test('split editing and deletion preserve settlement consistency without duplicate expenses', () async {
    final actions = FinanceActions(store);
    final id = await actions.createSplit(
      name: 'Bill',
      total: 100000,
      participants: ['me', 'a'],
      shares: [50000, 50000],
      payer: 'me',
    );
    final record = store.documents['splits']![id]!;
    await actions.settle(record, 'a', 20000);
    await actions.createSplit(
      name: 'Updated bill',
      total: 120000,
      participants: ['me', 'a'],
      shares: [60000, 60000],
      payer: 'me',
      existingEntry: record['entryId'] as String,
      existingSplit: id,
    );
    expect(store.entries.where((e) => e.type == 'expense').length, 1);
    expect(store.stats().monthlySpent, 60000);
    expect(actions.balances['a'], 40000);
    await expectLater(
      actions.createSplit(
        name: 'Invalid edit',
        total: 10000,
        participants: ['me', 'a'],
        shares: [5000, 5000],
        payer: 'me',
        existingEntry: record['entryId'] as String,
        existingSplit: id,
      ),
      throwsStateError,
    );
    await actions.deleteSplit(store.documents['splits']![id]!);
    expect(store.stats().monthlySpent, 0);
    expect(actions.balances, isEmpty);
    expect(store.list('settlements').every((s) => s['deleted'] == true), true);
  });
  test(
    'JSON backups restore all new record types and recurrence frequencies',
    () async {
      await store.put('contacts', 'backup-contact', {'name': 'Friend'});
      await store.put('wishlist', 'backup-wish', {
        'name': 'Purchase',
        'amount': 20000,
        'status': 'active',
        'due': now.toIso8601String(),
      });
      await store.put('recurring', 'quarterly', {
        'name': 'Insurance',
        'amount': 100000,
        'frequency': 'quarterly',
        'next': '2026-12-20',
        'status': 'active',
      });
      final other = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await other.open();
      try {
        await other.restoreBackup(store.exportJson());
        expect(
          other.documents['contacts']!['backup-contact']!['name'],
          'Friend',
        );
        expect(other.documents['wishlist']!['backup-wish']!['amount'], 20000);
        expect(
          other.documents['recurring']!['quarterly']!['frequency'],
          'quarterly',
        );
        expect(
          other.documents['queue']!.containsKey('wishlist:backup-wish'),
          true,
        );
      } finally {
        other.dispose();
      }
    },
  );
  test('cash flow follows full bill payments and settlements while spending follows my share', () async {
    final actions = FinanceActions(store);
    final id = await actions.createSplit(
      name: 'Dinner',
      total: 120000,
      participants: ['me', 'friend'],
      shares: [40000, 80000],
      payer: 'me',
    );
    final today = indiaNow();
    final start = DateTime(today.year, today.month),
        end = DateTime(today.year, today.month + 1);
    expect(actions.cashFlow(start, end), -120000);
    expect(store.stats().monthlySpent, 40000);
    await actions.settle(store.documents['splits']![id]!, 'friend', 30000);
    expect(actions.cashFlow(start, end), -90000);
    expect(store.stats().monthlySpent, 40000);
    await actions.loan('friend', 20000, lent: false);
    expect(actions.cashFlow(start, end), -70000);
  });
  test('SQL schema migration preserves original prototype expenses', () async {
    final dir = await Directory.systemTemp.createTemp('schema-one-');
    final file = File('${dir.path}/ledger.sqlite');
    final old = AppDatabase.testing(NativeDatabase(file));
    await old.upsertExpense(
      ExpensesCompanion.insert(
        id: 'legacy-real',
        amountPaise: 12345,
        categoryId: 'food',
        transactionDate: now,
        paymentMethod: 'UPI',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await old.customStatement('DROP TABLE records');
    await old.customStatement('PRAGMA user_version = 1');
    await old.close();
    final migrated = LedgerStore(
      AppDatabase.testing(NativeDatabase(file)),
      DemoCipher(),
    );
    try {
      await migrated.open();
      expect(migrated.entries.single.id, 'legacy-real');
      expect(migrated.entries.single.amount, 12345);
      expect(migrated.settings['featuresVersion'], 1);
    } finally {
      await migrated.db.close();
      migrated.dispose();
      await dir.delete(recursive: true);
    }
  });
  test(
    'smart budget divides remaining monthly amount by days including today',
    () async {
      await store.save(Entry(amount: 1400000, date: DateTime(2026, 12, 1)));
      final smart = SmartBudget(store, at: now);
      expect(smart.days, 15);
      expect(smart.recommended, 40000);
      expect(smart.configured, 100000);
      await store.updateSettings({'adaptiveBudget': true});
      expect(smart.effective, 40000);
      final edit = store.entries.single.copy()..amount = 1500000;
      await store.save(edit);
      expect(smart.recommended, 33333);
      await store.deleteEntry(edit);
      expect(smart.recommended, 133333);
    },
  );
  test(
    'essential recurring and future confirmed bills are reserved once',
    () async {
      await store.put('recurring', 'rent', {
        'name': 'Rent',
        'amount': 300000,
        'next': '2026-12-20',
        'start': '2026-12-20',
        'frequency': 'monthly',
        'status': 'active',
        'essential': true,
      });
      final smart = SmartBudget(store, at: now);
      expect(smart.reserved, 300000);
      await store.save(
        Entry(
          amount: 300000,
          merchant: 'Rent',
          essential: true,
          date: DateTime(2026, 12, 20),
        ),
      );
      expect(
        smart.reserved,
        300000,
      ); // future record and scheduled bill are one commitment
      await store.save(
        Entry(
          amount: 100000,
          merchant: 'Insurance',
          essential: true,
          date: DateTime(2026, 12, 22),
        ),
      );
      expect(smart.reserved, 400000);
      final future = store.entries.first.copy()
        ..date = DateTime(2026, 12, 17, 9);
      await store.save(future);
      expect(smart.reserved, 100000); // already counted in spending
      expect(smart.stats.monthlySpent, 300000);
    },
  );
  test('exhausted budgets never produce negative allowances across month boundaries', () async {
    await store.save(Entry(amount: 2100000, date: DateTime(2026, 12, 1)));
    expect(SmartBudget(store, at: now).recommended, 0);
    expect(SmartBudget(store, at: DateTime(2027, 1, 1)).days, 31);
    expect(SmartBudget(store, at: DateTime(2028, 2, 28)).days, 2);
  });
  test('purchase checker compares essential reservations without creating expenses', () async {
    await store.put('recurring', 'bill', {
      'name': 'Essential bill',
      'amount': 100000,
      'next': '2026-12-20',
      'frequency': 'monthly',
      'essential': true,
      'status': 'active',
    });
    final smart = SmartBudget(store, at: now);
    expect(PurchaseImpact(smart, 10000).level, 'green');
    expect(PurchaseImpact(smart, 600000).level, 'orange');
    expect(PurchaseImpact(smart, 1950000).level, 'red');
    expect(PurchaseImpact(smart, 3000000).afterDaily, 0);
    expect(store.entries, isEmpty);
  });
  test('calendar uses historical limits and distinguishes missing records from no-spend days', () async {
    await store.put('dailyBudgets', '2026-12-01', {'limit': 50000});
    await store.save(Entry(amount: 60000, date: DateTime(2026, 12, 1)));
    await store.save(Entry(amount: 10000, date: DateTime(2026, 12, 2)));
    await store.put('noSpend', '2026-12-03', {'deleted': false});
    final calendar = CalendarSummary(
      store,
      DateTime(2026, 12),
      at: DateTime(2026, 12, 6),
    );
    expect(calendar.recorded, 2);
    expect(calendar.unrecorded, 4);
    expect(calendar.overspending, 1);
    expect(calendar.highest, DateTime(2026, 12, 1));
    expect(calendar.streak, 2);
    expect(calendar.limit(DateTime(2026, 12, 1)), 50000);
  });
  test(
    'month-end recurrence preserves the original anchor through February',
    () {
      final r = {'frequency': 'monthly', 'anchorDay': 31};
      final feb = recurrenceDate(r, DateTime(2028, 1, 31));
      expect(feb, DateTime(2028, 2, 29));
      expect(recurrenceDate(r, feb), DateTime(2028, 3, 31));
      expect(
        recurrenceDate({'frequency': 'quarterly'}, DateTime(2026, 1, 31)),
        DateTime(2026, 4, 30),
      );
      expect(
        recurrenceDate({'frequency': 'half-yearly'}, DateTime(2026, 1, 10)),
        DateTime(2026, 7, 10),
      );
      expect(
        recurrenceDate({
          'frequency': 'custom',
          'customDays': 10,
        }, DateTime(2026, 1, 1)),
        DateTime(2026, 1, 11),
      );
      expect(
        recurrenceDate({'frequency': 'yearly'}, DateTime(2028, 2, 29)),
        DateTime(2029, 2, 28),
      );
    },
  );
  test('recurring records stop at end dates and paused records do not reserve money', () {
    final r = {
      'frequency': 'weekly',
      'next': '2026-12-01',
      'status': 'active',
      'end': '2026-12-15',
    };
    expect(occurrences(r, DateTime(2026, 12), DateTime(2027, 1)).length, 3);
    expect(
      occurrences(
        {...r, 'status': 'paused'},
        DateTime(2026, 12),
        DateTime(2027, 1),
      ),
      isEmpty,
    );
  });
  test(
    'EMI confirmation advances once and never creates an automatic expense',
    () async {
      await store.put('recurring', 'emi', {
        'name': 'Vehicle EMI',
        'amount': 500000,
        'frequency': 'monthly',
        'next': '2026-12-17',
        'start': '2026-12-17',
        'status': 'active',
        'installments': 2,
        'paidInstallments': 1,
      });
      expect(store.entries, isEmpty);
      final payment = Entry(amount: 500000, merchant: 'Vehicle EMI', date: now);
      await store.save(payment);
      final bill = store.documents['recurring']!['emi']!;
      await FinanceActions(store).confirmRecurring(bill, payment);
      await FinanceActions(store).confirmRecurring(bill, payment);
      expect(store.documents['recurring']!['emi']!['paidInstallments'], 2);
      expect(store.documents['recurring']!['emi']!['status'], 'completed');
      expect(store.entries.where((e) => e.type == 'expense').length, 1);
    },
  );
  test('automatic matching links an approved recurring payment without duplicating it', () async {
    await store.put('recurring', 'net', {
      'name': 'Internet',
      'amount': 100000,
      'frequency': 'monthly',
      'next': '2026-12-17',
      'status': 'active',
    });
    final entry = Entry(amount: 100000, merchant: 'Internet', date: now);
    await store.save(entry);
    expect(await FinanceActions(store).matchRecurring(entry), true);
    expect(await FinanceActions(store).matchRecurring(entry), false);
    expect(store.entries.where((e) => e.type == 'expense').length, 1);
    expect(store.documents['recurring']!['net']!['next'], '2027-01-17');
  });
  test('equal and percentage allocations preserve every paise', () {
    expect(splitAmounts(100, [1, 1, 1]), [34, 33, 33]);
    expect(splitAmounts(120000, [50, 25, 25]), [60000, 30000, 30000]);
    expect(() => splitAmounts(100, [0, 0]), throwsFormatException);
  });
  test(
    'personal share, cash paid, partial and full settlements remain separate',
    () async {
      final actions = FinanceActions(store);
      final id = await actions.createSplit(
        name: 'Restaurant',
        total: 120000,
        participants: ['me', 'a', 'b'],
        shares: [40000, 40000, 40000],
        payer: 'me',
      );
      final split = store.documents['splits']![id]!;
      expect(store.stats().monthlySpent, 40000);
      expect(split['cashPaid'], 120000);
      expect(actions.balances, {'a': 40000, 'b': 40000});
      await actions.settle(split, 'a', 10000);
      expect(actions.balances['a'], 30000);
      await actions.settle(split, 'a', 30000);
      expect(actions.balances['a'], 0);
      expect(store.stats().monthlySpent, 40000);
      expect(store.entries.where((e) => e.type == 'expense').length, 1);
      expect(store.entries.where((e) => e.type == 'settlement').length, 2);
      await expectLater(actions.settle(split, 'a', 1), throwsFormatException);
    },
  );
  test(
    'borrowed and lent balances and externally paid bills do not double count',
    () async {
      final actions = FinanceActions(store);
      await actions.loan('a', 20000, lent: true);
      await actions.loan('a', 5000, lent: false);
      expect(actions.balances['a'], 15000);
      expect(store.stats().monthlySpent, 0);
      await actions.createSplit(
        name: 'Shared meal',
        total: 60000,
        participants: ['me', 'b'],
        shares: [30000, 30000],
        payer: 'b',
      );
      expect(actions.balances['b'], -30000);
      expect(store.stats().monthlySpent, 30000);
    },
  );
  test(
    'linking an original expense replaces its full amount with my share',
    () async {
      final original = Entry(amount: 120000);
      await store.save(original);
      await FinanceActions(store).createSplit(
        name: 'Bill',
        total: 120000,
        participants: ['me', 'a'],
        shares: [60000, 60000],
        payer: 'me',
        existingEntry: original.id,
      );
      expect(store.entries.length, 1);
      expect(store.stats().monthlySpent, 60000);
    },
  );
  test('skipping wishlist purchases is idempotent and does not create income or expenses', () async {
    await store.put('wishlist', 'wish', {
      'name': 'Headphones',
      'amount': 200000,
      'category': 'shopping',
      'status': 'active',
      'due': now.add(const Duration(hours: 48)).toIso8601String(),
    });
    final item = store.documents['wishlist']!['wish']!;
    await FinanceActions(store).skip(item);
    await FinanceActions(store).skip(item);
    expect(store.list('avoided').length, 1);
    expect(store.stats().income, 0);
    expect(store.stats().monthlySpent, 0);
    expect(DateTime.parse(item['due'] as String).difference(now).inHours, 48);
  });
  test(
    'feature data migration preserves an old cooldown and existing expenses',
    () async {
      final dir = await Directory.systemTemp.createTemp('feature-migration-');
      final file = File('${dir.path}/ledger.sqlite');
      final first = LedgerStore(
        AppDatabase.testing(NativeDatabase(file)),
        DemoCipher(),
      );
      await first.open();
      await first.save(Entry(id: 'keep', amount: 10000));
      await first.put('cooldowns', 'old', {
        'name': 'Legacy',
        'amount': 20000,
        'status': 'waiting',
        'due': now.toIso8601String(),
      });
      await first.updateSettings({'featuresVersion': 0});
      await first.db.close();
      first.dispose();
      final second = LedgerStore(
        AppDatabase.testing(NativeDatabase(file)),
        DemoCipher(),
      );
      try {
        await second.open();
        expect(second.entries.single.id, 'keep');
        expect(second.documents['wishlist']!['old']!['status'], 'active');
        expect(second.list('cooldowns').length, 1);
        await second.reload();
        expect(second.list('wishlist').length, 1);
      } finally {
        await second.db.close();
        second.dispose();
        await dir.delete(recursive: true);
      }
    },
  );
}
