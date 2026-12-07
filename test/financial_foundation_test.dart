import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/financial_foundation.dart';
import 'package:my_expense_tracker/core/services/finance_tools.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  late LedgerStore store;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
  });
  tearDown(() => store.dispose());
  test('legacy entry JSON stays compatible and does not invent non-essential classification', () {
    final e = Entry(amount: 100);
    final json = e.toJson();
    expect(json.containsKey('accountId'), isFalse);
    expect(Entry.fromJson(json).nature, 'unclassified');
    expect(moneyInput(-50), '-0.50');
  });
  test(
    'salary boundaries clamp each month independently across leap years',
    () {
      final feb = BudgetCycle(DateTime(2024, 2, 29), 31);
      expect(feb.start, DateTime(2024, 2, 29));
      expect(feb.end, DateTime(2024, 3, 31));
      final before = BudgetCycle(DateTime(2025, 2, 27), 31);
      expect(before.start, DateTime(2025, 1, 31));
      expect(before.end, DateTime(2025, 2, 28));
      expect(
        BudgetCycle(DateTime(2026, 1, 2), 25).start,
        DateTime(2025, 12, 25),
      );
    },
  );
  test(
    'transfers alter account balances without consumption or income',
    () async {
      for (final id in ['bank', 'cash']) {
        await store.put('accounts', id, {
          'name': id,
          'type': id == 'bank' ? 'savings' : 'cash',
          'openingBalance': id == 'bank' ? 100000 : 0,
          'openingDate': '2026-01-01',
        });
      }
      await FinancialLedger(store)
          .transfer('bank', 'cash', 50000, DateTime(2026, 12, 1));
      expect(FinancialLedger(store).balance('bank'), 50000);
      expect(FinancialLedger(store).balance('cash'), 50000);
      expect(store.stats().monthlySpent, 0);
      expect(store.stats().income, 0);
      await FinancialLedger(store)
          .reconcile('cash', 49000, DateTime(2026, 12, 2));
      expect(FinancialLedger(store).balance('cash'), 49000);
      expect(store.stats().monthlySpent, 0);
    },
  );
  test('cashback loans redemptions and borrowing do not become income or consumption', () async {
    for (final type in [
      'cashback',
      'loan_disbursement',
      'redemption',
      'borrowed',
      'lent',
      'loan_repayment',
      'settlement',
    ]) {
      await store.save(Entry(amount: 10000, type: type));
    }
    expect(store.stats().monthlySpent, 0);
    expect(store.stats().income, 0);
  });
  test(
    'partial refunds cannot exceed original amount through repository',
    () async {
      await store.save(Entry(id: 'purchase', amount: 10000));
      await store.save(
        Entry(amount: 4000, type: 'refund', linkedId: 'purchase'),
      );
      await expectLater(
        store.save(Entry(amount: 7000, type: 'refund', linkedId: 'purchase')),
        throwsFormatException,
      );
      expect(store.stats().monthlySpent, 6000);
    },
  );
  test('cycle allowances exclude previous-cycle spending', () async {
    await store.setBudgets(
      BudgetSettings()
        ..monthly = 100000
        ..cycleStartDay = 25,
    );
    await store.save(Entry(amount: 10000, date: DateTime(2026, 11, 24)));
    await store.save(Entry(amount: 20000, date: DateTime(2026, 11, 26)));
    final budget = SmartBudget(store, at: DateTime(2026, 12, 6));
    expect(budget.remaining, 80000);
    expect(budget.days, 19);
  });
  test('one savings transfer cannot be allocated twice across goals', () async {
    for (final id in ['a', 'b']) {
      await store.put('goals', id, {
        'name': id,
        'target': 100000,
        'saved': 0,
        'date': '2027-12-01',
      });
    }
    await store.save(Entry(id: 'saving', amount: 10000, type: 'transfer'));
    final finance = FinancialLedger(store);
    await finance.allocate('a', 7000, entryId: 'saving');
    await expectLater(
      finance.allocate('b', 4000, entryId: 'saving'),
      throwsFormatException,
    );
    await finance.allocate('a', 1000, withdrawal: true, entryId: 'saving');
    await finance.allocate('b', 4000, entryId: 'saving');
    expect(store.stats().monthlySpent, 0);
  });
  test('restored legacy loans and settlements migrate idempotently', () async {
    await store.put('splits', 'legacy', {
      'name': 'Loan',
      'kind': 'lent',
      'amount': 10000,
      'date': '2026-12-01',
      'balances': {'friend': 10000},
    });
    await store.put('settlements', 'partial', {
      'splitId': 'legacy',
      'contact': 'friend',
      'amount': 3000,
      'direction': 'received',
      'date': '2026-12-02',
    });
    await store.migrateLegacyCashMovements();
    await store.migrateLegacyCashMovements();
    expect(store.entries.length, 2);
    expect(store.stats().monthlySpent, 0);
    expect(store.stats().income, 0);
    expect(
      FinanceActions(store).cashFlow(DateTime(2026, 12), DateTime(2027)),
      -7000,
    );
    expect(FinanceActions(store).balances['friend'], 7000);
  });
  test(
    'preference backup is opt in and excludes authentication data',
    () async {
      await store.updateSettings({'notificationLanguage': 'hi_latn'});
      expect(store.documents['preferences']?['main'], isNull);
      await store.updateSettings({
        'backupPreferences': true,
        'notificationPersonality': 'Funny',
        'google_access': 'synthetic-secret',
      });
      final values = store.documents['preferences']!['main']!['values'] as Map;
      expect(values['notificationLanguage'], 'hi_latn');
      expect(values['notificationPersonality'], 'Funny');
      expect(values.containsKey('google_access'), false);
      await store.updateSettings({'backupPreferences': false});
      expect(store.documents['preferences']!['main']!['deleted'], true);
    },
  );
}
