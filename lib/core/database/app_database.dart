import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

class Expenses extends Table {
  TextColumn get id => text()();
  IntColumn get amountPaise => integer()();
  TextColumn get categoryId => text()();
  TextColumn get subcategory => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get paymentMethod => text()();
  TextColumn get account => text().nullable()();
  TextColumn get reference => text().nullable()();
  TextColumn get tags => text().withDefault(const Constant(''))();
  TextColumn get nature =>
      text().withDefault(const Constant('non-essential'))();
  BoolColumn get recurring => boolean().withDefault(const Constant(false))();
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get status => text().withDefault(const Constant('confirmed'))();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get icon => text().withDefault(const Constant('category'))();
  TextColumn get color => text().withDefault(const Constant('#2E7D32'))();
  IntColumn get monthlyLimitPaise => integer().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {id};
}

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get period => text()();
  IntColumn get limitPaise => integer()();
  TextColumn get thresholds =>
      text().withDefault(const Constant('50,75,90,100'))();
}

class PendingTransactions extends Table {
  TextColumn get id => text()();
  IntColumn get amountPaise => integer()();
  TextColumn get merchant => text().nullable()();
  TextColumn get suggestedCategoryId => text().nullable()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get source => text()();
  TextColumn get sourceIdentifier => text().nullable()();
  IntColumn get confidence => integer().withDefault(const Constant(50))();
  TextColumn get rawMetadata => text().withDefault(const Constant('{}'))();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get fingerprint => text()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Expenses, Categories, Budgets, PendingTransactions])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.inMemory() : super(NativeDatabase.memory());
  AppDatabase.testing(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE TABLE IF NOT EXISTS records (kind TEXT NOT NULL, id TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(kind,id))',
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await customStatement(
          'CREATE TABLE IF NOT EXISTS records (kind TEXT NOT NULL, id TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(kind,id))',
        );
      }
    },
  );

  Future<List<Expense>> getConfirmedExpenses() =>
      (select(expenses)..where((row) => row.status.equals('confirmed'))).get();

  Future<void> upsertExpense(ExpensesCompanion expense) =>
      into(expenses).insertOnConflictUpdate(expense);

  Future<void> deleteExpense(String id) =>
      (delete(expenses)..where((row) => row.id.equals(id))).go();

  Future<List<PendingTransaction>> getPendingTransactions() => (select(
    pendingTransactions,
  )..where((row) => row.status.equals('pending'))).get();

  Future<void> upsertPending(PendingTransactionsCompanion pending) =>
      into(pendingTransactions).insertOnConflictUpdate(pending);

  Future<void> approvePending(String id) async {
    await transaction(() async {
      final pending =
          await (select(pendingTransactions)
                ..where((r) => r.id.equals(id) & r.status.equals('pending')))
              .getSingleOrNull();
      if (pending == null) return;
      final now = DateTime.now();
      await upsertExpense(
        ExpensesCompanion.insert(
          id: pending.id,
          amountPaise: pending.amountPaise,
          categoryId: pending.suggestedCategoryId ?? 'other',
          merchant: Value(pending.merchant),
          transactionDate: pending.transactionDate,
          paymentMethod: 'Other',
          source: Value(pending.source),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await (update(pendingTransactions)..where((row) => row.id.equals(id)))
          .write(const PendingTransactionsCompanion(status: Value('approved')));
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File(p.join(directory.path, 'selavu_control.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
