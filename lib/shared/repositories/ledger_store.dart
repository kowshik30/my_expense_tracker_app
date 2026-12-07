import '../../core/services/finance_tools.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../models/models.dart';

abstract interface class RecordCipher {
  Future<String> encrypt(String value);
  Future<String> decrypt(String value);
}

class DeviceCipher implements RecordCipher {
  static const channel = MethodChannel('selavu/device');
  @override
  Future<String> encrypt(String value) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw UnsupportedError(
        'Encrypted storage is supported on Android and iOS. Use demo mode on desktop.',
      );
    }
    return (await channel.invokeMethod<String>('encrypt', value))!;
  }

  @override
  Future<String> decrypt(String value) async =>
      (await channel.invokeMethod<String>('decrypt', value))!;
}

/// For isolated demo databases and tests only. Never used for real mobile data.
class DemoCipher implements RecordCipher {
  @override
  Future<String> encrypt(String value) async => value;
  @override
  Future<String> decrypt(String value) async => value;
}

final ledgerProvider = FutureProvider<LedgerStore>((ref) async {
  final mobile = Platform.isAndroid || Platform.isIOS;
  final store = LedgerStore(
    mobile ? AppDatabase() : AppDatabase.inMemory(),
    mobile ? DeviceCipher() : DemoCipher(),
    demo: !mobile,
  );
  await store.open();
  ref.onDispose(store.dispose);
  return store;
});

class LedgerStore extends ChangeNotifier {
  LedgerStore(this.db, this.cipher, {this.demo = false});
  final AppDatabase db;
  final RecordCipher cipher;
  bool demo;
  final Map<String, Map<String, Map<String, dynamic>>> documents = {};
  final List<Entry> entries = [];
  BudgetSettings budgets = BudgetSettings();
  Future<void> Function(Entry, bool)? onConfirmed;
  Future<void> Function(Entry)? onDetected;
  Future<void> Function(Entry)? onResolved;
  void refresh() => notifyListeners();
  Future<void>? _refreshing;
  Future<void> reload() =>
      _refreshing ??= _reload().whenComplete(() => _refreshing = null);
  Future<void> _reload() async {
    await open();
    notifyListeners();
  }

  String merchantKey(String value) =>
      sha256.convert(utf8.encode(value.trim().toLowerCase())).toString();
  Map<String, dynamic> get settings => documents['settings']?['main'] ?? {};
  List<Map<String, dynamic>> list(String kind) =>
      documents[kind]?.values.toList() ?? [];
  Map<String, String> get categories => {
    for (final c in list('categories').where((c) => c['archived'] != true))
      c['id'] as String: c['name'] as String,
  };
  LedgerStats stats([DateTime? date]) =>
      LedgerStats(entries, budgets, date ?? indiaNow());
  Future<void> open() async {
    await db.customStatement('PRAGMA secure_delete = ON');
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS records (kind TEXT NOT NULL, id TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(kind,id))',
    );
    final loaded = <String, Map<String, Map<String, dynamic>>>{};
    for (final row
        in await db.customSelect('SELECT kind,id,payload FROM records').get()) {
      final value = jsonDecode(
        await cipher.decrypt(row.read<String>('payload')),
      ) as Map<String, dynamic>;
      (loaded[row.read<String>('kind')] ??= {})[row.read<String>('id')] = value;
    }
    // Keep the current snapshot visible while decryption is in flight.
    documents
      ..clear()
      ..addAll(loaded);
    entries.clear();
    entries.addAll(list('entries').map(Entry.fromJson));
    budgets = BudgetSettings.fromJson(documents['budgets']?['main'] ?? {});
    if (documents['budgets']?['main'] == null) {
      await put('budgets', 'main', budgets.toJson(), queue: false);
    }
    if (list('categories').isEmpty) {
      for (final category in defaultCategories.entries) {
        await put('categories', category.key, {
          'id': category.key,
          'name': category.value,
          'icon': 'category',
          'color': 0xff1b5e45,
          'archived': false,
        }, queue: false);
      }
    }
    // Migrate the prototype's real records, excluding its unlabelled synthetic data.
    if (settings['legacyMigrated'] != true) {
      for (final old in await db.getConfirmedExpenses()) {
        if (!old.id.startsWith('demo-')) {
          await save(
            Entry(
              id: old.id,
              amount: old.amountPaise,
              category: old.categoryId,
              subcategory: old.subcategory ?? '',
              merchant: old.merchant ?? '',
              description: old.description ?? '',
              date: old.transactionDate,
              method: old.paymentMethod,
              account: maskAccount(old.account ?? ''),
              reference: old.reference ?? '',
              tags: old.tags,
              essential: old.nature == 'essential',
              recurring: old.recurring,
              source: old.source,
              created: old.createdAt,
              updated: old.updatedAt,
            ),
          );
        }
      }
      for (final old in await db.getPendingTransactions()) {
        if (!entries.any((e) => e.id == old.id)) {
          await save(
            Entry(
              id: old.id,
              amount: old.amountPaise,
              merchant: old.merchant ?? '',
              category: old.suggestedCategoryId ?? 'other',
              date: old.transactionDate,
              source: old.source,
              sourceId: old.sourceIdentifier ?? '',
              confidence: old.confidence,
              status: 'pending',
            ),
          );
        }
      }
      // Preserve prototype tables as rollback data until the user exports and confirms cleanup.
      final hasLegacy =
          (await db.select(db.expenses).get()).isNotEmpty ||
          (await db.select(db.pendingTransactions).get()).isNotEmpty;
      await updateSettings({'legacyPlaintextPresent': hasLegacy});
      await updateSettings({'legacyMigrated': true});
      await db.customStatement('VACUUM');
    }
    if (settings['featuresVersion'] != 1) {
      for (final old in list('cooldowns')) {
        if (documents['wishlist']?.containsKey(old['id']) != true) {
          await put('wishlist', old['id'] as String, {
            ...old,
            'category': 'other',
            'priority': 'medium',
            'reason': '',
            'link': '',
            'status': old['status'] == 'waiting' ? 'active' : old['status'],
          });
        }
      }
      await updateSettings({'featuresVersion': 1});
    }
    if (documents['dailyBudgets']?.containsKey(dayKey(indiaNow())) != true) {
      await put('dailyBudgets', dayKey(indiaNow()), {
        'limit': budgets.dayLimit(indiaNow()),
      }, queue: false);
    }
    if (settings['finalUpgradeVersion'] != 1) {
      for (final t in [
        ('tea', 'Tea', 1500, 'tea'),
        ('breakfast', 'Breakfast', 6000, 'food'),
        ('lunch', 'Lunch', 12000, 'food'),
        ('petrol', 'Petrol', 50000, 'fuel'),
        ('snacks', 'Snacks', 3000, 'tea'),
      ]) {
        if (documents['expenseTemplates']?.containsKey(t.$1) != true) {
          await put('expenseTemplates', t.$1, {
            'name': t.$2,
            'amount': t.$3,
            'category': t.$4,
            'merchant': '',
          }, queue: false);
        }
      }
      await updateSettings({
        'finalUpgradeVersion': 1,
        'silentMode':
            settings['silentMode'] ?? settings['personality'] == 'Silent mode',
        'personality': settings['personality'] == 'Silent mode'
            ? 'Friendly'
            : settings['personality'] ?? 'Friendly',
        'notificationLanguage':
            settings['notificationLanguage'] ??
            (settings['language'] == 'English' ? 'en' : 'ta_latn'),
        'notificationPersonality':
            settings['notificationPersonality'] ?? 'Friendly',
      });
    }
    if (demo && entries.isEmpty) await loadDemo();
    await migrateLegacyCashMovements();
  }

  Future<void> migrateLegacyCashMovements() async {
    // Stable-ID migration: legacy contact cash movements become ledger entries,
    // while their contact/settlement documents keep the same IDs and balances.
    for (final split
        in list('splits')
            .where(
              (s) =>
                  s['deleted'] != true &&
                  ['lent', 'borrowed'].contains(s['kind']) &&
                  s['entryId'] == null,
            )
            .toList()) {
      final entry = Entry(
        id: 'legacy-loan:${split['id']}',
        amount: split['amount'] as int,
        type: split['kind'] as String,
        linkedId: split['id'] as String,
        date: DateTime.parse(split['date'] as String),
        description: 'Migrated contact cash movement',
      );
      if (!entries.any((e) => e.id == entry.id)) {
        await save(entry, fromCloud: true);
      }
      await put('splits', split['id'] as String, {
        ...split,
        'entryId': entry.id,
      });
    }
    for (final settlement in list(
      'settlements',
    ).where((s) => s['deleted'] != true && s['entryId'] == null).toList()) {
      final entry = Entry(
        id: 'legacy-settlement:${settlement['id']}',
        amount: settlement['amount'] as int,
        type: 'settlement',
        cashDirection: settlement['direction'] == 'received' ? 'in' : 'out',
        linkedId: settlement['splitId'] as String,
        date: DateTime.parse(settlement['date'] as String),
        description: 'Migrated contact settlement',
      );
      if (!entries.any((e) => e.id == entry.id)) {
        await save(entry, fromCloud: true);
      }
      await put('settlements', settlement['id'] as String, {
        ...settlement,
        'entryId': entry.id,
      });
    }
    await rebuildSavingsAllocations();
  }

  Future<void> rebuildSavingsAllocations() async {
    for (final goal in list(
      'goals',
    ).where((g) => g['deleted'] != true && g['openingSaved'] is int)) {
      final net = list('savingsContributions')
          .where((c) => c['deleted'] != true && c['goalId'] == goal['id'])
          .fold<int>(
            0,
            (s, c) =>
                s + (c['withdrawal'] == true ? -1 : 1) * (c['amount'] as int),
          );
      final saved = (goal['openingSaved'] as int) + net;
      if (saved < 0) {
        throw const FormatException(
          'Savings allocation history has an invalid negative balance',
        );
      }
      if (saved != goal['saved']) {
        await put('goals', goal['id'] as String, {
          ...goal,
          'saved': saved,
        }, queue: false);
      }
    }
  }

  Future<void> _write(
    String kind,
    String id,
    Map<String, dynamic> value,
  ) async {
    final encoded = await cipher.encrypt(jsonEncode(value));
    await db.customStatement(
      'INSERT INTO records(kind,id,payload) VALUES(?,?,?) ON CONFLICT(kind,id) DO UPDATE SET payload=excluded.payload',
      [kind, id, encoded],
    );
  }

  Future<void> put(
    String kind,
    String id,
    Map<String, dynamic> value, {
    bool queue = true,
  }) async {
    const timed = {
      'contacts',
      'splits',
      'settlements',
      'wishlist',
      'avoided',
      'recurring',
      'dailyBudgets',
      'recurringPayments',
      'noSpend',
      'categories',
      'budgets',
      'goals',
      'accounts',
      'savingsContributions',
      'merchantRules',
      'expenseTemplates',
      'refundPlans',
      'preferences',
    };
    final stamp = DateTime.now().toUtc().toIso8601String();
    final data = {
      ...value,
      'id': id,
      if (timed.contains(kind))
        'created':
            value['created'] ?? documents[kind]?[id]?['created'] ?? stamp,
      if (timed.contains(kind))
        'updated': queue ? stamp : value['updated'] ?? stamp,
    };
    final item = {
      'id': '$kind:$id',
      'kind': kind,
      'recordId': id,
      'attempts': 0,
      'error': '',
      'updated': DateTime.now().toUtc().toIso8601String(),
    };
    await db.transaction(() async {
      await _write(kind, id, data);
      if (queue && !demo) await _write('queue', item['id'] as String, item);
    });
    (documents[kind] ??= {})[id] = data;
    if (queue && !demo) {
      (documents['queue'] ??= {})[item['id'] as String] = item;
    }
    notifyListeners();
  }

  Future<void> remove(String kind, String id) async {
    await db.customStatement('DELETE FROM records WHERE kind=? AND id=?', [
      kind,
      id,
    ]);
    documents[kind]?.remove(id);
    notifyListeners();
  }

  Future<void> updateSettings(
    Map<String, dynamic> value,
  ) => db.transaction(() async {
    // A background isolate may have changed other settings since this
    // store loaded. Merge with the persisted record inside the transaction.
    final row = await db
        .customSelect(
          "SELECT payload FROM records WHERE kind = 'settings' AND id = 'main'",
        )
        .getSingleOrNull();
    final latest = row == null
        ? <String, dynamic>{}
        : jsonDecode(await cipher.decrypt(row.read<String>('payload')))
              as Map<String, dynamic>;
    await put('settings', 'main', {...latest, ...value}, queue: false);
    if (settings['backupPreferences'] == true) {
      await put('preferences', 'main', {
        'name': 'Notification preferences',
        'values': {
          for (final k in backedUpPreferenceKeys)
            if (settings.containsKey(k)) k: settings[k],
        },
      });
    } else if (value['backupPreferences'] == false &&
        documents['preferences']?['main'] != null) {
      await put('preferences', 'main', {
        'name': 'Notification preferences',
        'deleted': true,
        'values': {},
      });
    }
    if (value.containsKey('adaptiveBudget')) await captureDailyBudget();
  });
  Future<void> setBudgets(BudgetSettings value) async {
    await put('budgets', 'main', value.toJson());
    budgets = value;
    await captureDailyBudget();
    notifyListeners();
  }

  Future<void> captureDailyBudget() async {
    final day = dayKey(indiaNow());
    final effective = SmartBudget(this).effective;
    if (documents['dailyBudgets']?[day]?['limit'] != effective) {
      await put('dailyBudgets', day, {
        'limit': effective,
        'adaptive': settings['adaptiveBudget'] == true,
      });
    }
  }

  Future<void> save(Entry entry, {bool fromCloud = false}) async {
    if (entry.amount <= 0) {
      throw const FormatException('Amount must be positive');
    }
    if (!transactionTypes.containsKey(entry.type)) {
      throw const FormatException('Choose a supported transaction type');
    }
    if (!fromCloud) {
      final allocated = list('savingsContributions')
          .where((c) => c['deleted'] != true && c['entryId'] == entry.id)
          .fold<int>(
            0,
            (s, c) =>
                s + (c['withdrawal'] == true ? -1 : 1) * (c['amount'] as int),
          );
      if (allocated > 0 &&
          (entry.deleted ||
              entry.amount < allocated ||
              !['transfer', 'investment'].contains(entry.type))) {
        throw const FormatException(
          'Withdraw linked goal allocations before deleting or reducing their source transfer',
        );
      }
    }
    if (entry.accountId.isNotEmpty && entry.accountId == entry.toAccountId) {
      throw const FormatException(
        'Source and destination accounts must differ',
      );
    }
    if (!fromCloud && entry.type == 'expense') {
      final refunded = entries
          .where(
            (e) => e.confirmed && e.type == 'refund' && e.linkedId == entry.id,
          )
          .fold(0, (s, e) => s + e.amount);
      if (refunded > 0 && (entry.deleted || entry.amount < refunded)) {
        throw const FormatException(
          'Keep the original expense at least as large as its linked refunds. Remove linked refunds before deleting it.',
        );
      }
    }
    if (!fromCloud && entry.confirmed && entry.type == 'refund') {
      final original = entries
          .where(
            (e) => e.id == entry.linkedId && e.type == 'expense' && e.confirmed,
          )
          .firstOrNull;
      final prior = entries
          .where(
            (e) =>
                e.id != entry.id &&
                e.linkedId == entry.linkedId &&
                e.type == 'refund' &&
                e.confirmed,
          )
          .fold(0, (s, e) => s + e.amount);
      if (original == null || prior + entry.amount > original.amount) {
        throw const FormatException(
          'Refund must link an expense and stay within its unrefunded amount',
        );
      }
    }
    final newlyConfirmed =
        entry.confirmed &&
        !entry.deleted &&
        !entries.any(
          (existing) => existing.id == entry.id && existing.confirmed,
        );
    if (entry.taxAmount != null &&
        (entry.taxAmount! < 0 || entry.taxAmount! > entry.amount)) {
      throw const FormatException(
        'Tax must be between zero and the final amount',
      );
    }
    entry.account = maskAccount(entry.account);
    if (entry.accountId.isEmpty && entry.account.isNotEmpty) {
      final suffix = RegExp(r'\d{4}$').firstMatch(entry.account)?.group(0);
      final matches = list('accounts')
          .where(
            (a) =>
                a['archived'] != true &&
                a['deleted'] != true &&
                suffix != null &&
                RegExp(r'\d{4}$')
                        .firstMatch('${a['number'] ?? ''}')
                        ?.group(0) ==
                    suffix,
          )
          .toList();
      if (matches.length == 1) entry.accountId = matches.single['id'] as String;
    }
    if (!fromCloud && entry.classification == null) {
      final nature = documents['categories']?[entry.category]?['natureDefault'];
      if (['essential', 'non-essential'].contains(nature)) {
        entry.classification = nature as String;
        entry.essential = nature == 'essential';
      }
    }
    if (!fromCloud) entry.updated = DateTime.now().toUtc();
    final prior = documents['entries']?[entry.id];
    await db.transaction(() async {
      if (!fromCloud && prior != null) {
        final before = {...prior}..remove('updated');
        final after = entry.toJson()..remove('updated');
        if (jsonEncode(before) != jsonEncode(after)) {
          await put('audit', const Uuid().v4(), {
            'entryId': entry.id,
            'before': prior,
            'after': entry.toJson(),
            'date': DateTime.now().toUtc().toIso8601String(),
          }, queue: false);
        }
      }
      await put(
        'entries',
        entry.id,
        entry.toJson(),
        queue: !fromCloud && (entry.confirmed || entry.deleted),
      );
    });
    final index = entries.indexWhere((e) => e.id == entry.id);
    if (index < 0) {
      entries.add(entry);
    } else {
      entries[index] = entry;
    }
    if (entry.confirmed && entry.merchant.trim().isNotEmpty && !fromCloud) {
      await put('merchants', merchantKey(entry.merchant), {
        'category': entry.category,
        'name': entry.merchant,
      }, queue: false);
    }
    if (!fromCloud) await captureDailyBudget();
    notifyListeners();
    if (entry.confirmed && !fromCloud) {
      await onConfirmed?.call(entry, newlyConfirmed);
    }
    if (!fromCloud &&
        (entry.confirmed || entry.status == 'rejected' || entry.deleted)) {
      await onResolved?.call(entry);
    }
  }

  Future<void> deleteEntry(Entry entry) async {
    if (list('splits')
        .any((r) => r['entryId'] == entry.id && r['deleted'] != true)) {
      throw StateError(
        'Delete this bill in Split Expenses to keep its balances and settlements consistent',
      );
    }
    await save(entry.copy()..deleted = true);
  }

  Future<void> approve(Entry entry) async {
    if (entry.status != 'pending' && entry.status != 'later') return;
    if (entry.type == 'refund' &&
        !entries.any(
          (e) => e.id == entry.linkedId && e.type == 'expense' && e.confirmed,
        )) {
      throw StateError(
        'Edit this refund and link its original expense before approving',
      );
    }
    if (entry.possibleDuplicate.isNotEmpty) {
      throw StateError('Resolve the possible duplicate first');
    }
    await save(entry.copy()..status = 'confirmed');
  }

  Future<void> reject(Entry entry) => save(entry.copy()..status = 'rejected');
  Future<void> ingest(
    Entry detected, {
    bool notify = false,
  }) => db.transaction(() async {
    final persisted = await db
        .customSelect(
          "SELECT id FROM records WHERE kind='entries' AND id=?",
          variables: [Variable<String>(detected.id)],
        )
        .getSingleOrNull();
    if (persisted != null) return;
    final exact = entries.where(
      (e) =>
          e.source == detected.source &&
              e.sourceId.isNotEmpty &&
              e.sourceId == detected.sourceId ||
          detected.sourceId.isNotEmpty &&
              e.sourceIds.contains('${detected.source}:${detected.sourceId}'),
    );
    if (exact.isNotEmpty) return;
    for (final existing in entries.where((e) => !e.deleted)) {
      if (existing.reference.isNotEmpty &&
          detected.reference.isNotEmpty &&
          existing.reference.toLowerCase() ==
              detected.reference.toLowerCase() &&
          existing.amount == detected.amount &&
          existing.type == detected.type &&
          (existing.account.isEmpty ||
              detected.account.isEmpty ||
              existing.account == detected.account) &&
          (existing.bank.isEmpty ||
              detected.bank.isEmpty ||
              existing.bank.toLowerCase() == detected.bank.toLowerCase())) {
        final merged = existing.copy()
          ..sourceIds = {
            ...existing.sourceIds,
            if (existing.sourceId.isNotEmpty)
              '${existing.source}:${existing.sourceId}',
            if (detected.sourceId.isNotEmpty)
              '${detected.source}:${detected.sourceId}',
          }.toList()
          ..sources = {
            ...existing.sources,
            existing.source,
            detected.source,
          }.toList();
        await save(merged);
        return;
      }
      if (existing.amount == detected.amount &&
          existing.type == detected.type &&
          existing.merchant.toLowerCase() == detected.merchant.toLowerCase() &&
          detected.date.difference(existing.date).inMinutes.abs() <= 10) {
        detected.possibleDuplicate = existing.id;
      }
    }
    detected.status = 'pending';
    detected.sourceIds = {
      ...detected.sourceIds,
      if (detected.sourceId.isNotEmpty)
        '${detected.source}:${detected.sourceId}',
    }.toList();
    await save(detected);
    if (notify) await onDetected?.call(detected);
  });

  String suggest(String merchant, {String sender = '', String account = ''}) {
    String normalize(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    final normalized = normalize(merchant);
    for (final rule in list(
      'merchantRules',
    ).where((r) => r['deleted'] != true)) {
      final pattern = normalize('${rule['name'] ?? ''}');
      if (pattern.isNotEmpty &&
          normalized.contains(pattern) &&
          ('${rule['sender'] ?? ''}'.isEmpty ||
              sender.toLowerCase().contains(
                '${rule['sender']}'.toLowerCase(),
              )) &&
          ('${rule['account'] ?? ''}'.isEmpty ||
              maskAccount(account).endsWith('${rule['account']}'))) {
        return rule['category'] as String;
      }
    }
    final name = merchant.toLowerCase().trim();
    final remembered = documents['merchants']?[merchantKey(name)]?['category'];
    if (remembered is String) return remembered;
    const rules = {
      'swiggy': 'food',
      'zomato': 'food',
      'uber': 'transport',
      'ola': 'transport',
      'rapido': 'transport',
      'netflix': 'subscriptions',
      'spotify': 'subscriptions',
      'indian oil': 'fuel',
      'bpcl': 'fuel',
      'hp petrol': 'fuel',
      'dmart': 'groceries',
      'bigbasket': 'groceries',
      'amazon': 'shopping',
      'flipkart': 'shopping',
    };
    for (final rule in rules.entries) {
      if (name.contains(rule.key)) return rule.value;
    }
    return 'other';
  }

  Future<void> loadDemo() async {
    if (!demo) throw StateError('Demo data requires an isolated demo store');
    final now = indiaNow();
    for (var i = 0; i < 28; i++) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: i));
      await save(
        Entry(
          id: 'demo-$i',
          amount: (i % 5 + 1) * 12500,
          category: i % 2 == 0 ? 'food' : 'groceries',
          merchant: i % 2 == 0 ? 'Swiggy' : 'DMart',
          date: date,
          source: 'demo',
          essential: i % 2 != 0,
        ),
      );
    }
    await updateSettings({'onboarded': true});
  }

  /// Called only after the user confirms destructive local deletion in Settings.
  Future<void> clear({bool eraseLegacy = false}) async {
    await db.transaction(() async {
      await db.customStatement('DELETE FROM records');
      if (eraseLegacy) {
        await db.delete(db.expenses).go();
        await db.delete(db.pendingTransactions).go();
        await db.delete(db.budgets).go();
        await db.delete(db.categories).go();
      }
    });
    await db.customStatement('VACUUM');
    documents.clear();
    entries.clear();
    budgets = BudgetSettings();
    notifyListeners();
  }

  Future<void> restoreBackup(String source) async {
    final parsed = jsonDecode(source);
    if (parsed is! Map ||
        parsed['version'] != 1 ||
        parsed['documents'] is! Map) {
      throw const FormatException('Unsupported backup format');
    }
    final allowed = {
      'entries',
      'categories',
      'budgets',
      'goals',
      'recurring',
      'challenges',
      'contributions',
      'cooldowns',
      'receipts',
      'merchants',
      'audit',
      ...featureSheets.keys,
    };
    final staged = <String, Map<String, Map<String, dynamic>>>{};
    for (final kind in allowed) {
      final records = (parsed['documents'] as Map)[kind];
      if (records == null) continue;
      if (records is! Map) {
        throw const FormatException('Invalid backup record group');
      }
      for (final record in records.values) {
        if (record is! Map) {
          throw const FormatException('Invalid backup record');
        }
        var data = Map<String, dynamic>.from(record);
        if (data['id'] is! String || (data['id'] as String).isEmpty) {
          throw const FormatException('Backup record needs an ID');
        }
        if (kind == 'entries') {
          final e = Entry.fromJson(data);
          if (e.amount <= 0 ||
              !transactionTypes.containsKey(e.type) ||
              ![
                'confirmed',
                'pending',
                'later',
                'rejected',
              ].contains(e.status)) {
            throw const FormatException('Invalid transaction in backup');
          }
          data = e.toJson();
        }
        if (kind == 'budgets') {
          final b = BudgetSettings.fromJson(data);
          if ([
            b.daily,
            b.monthly,
            b.weekday,
            b.weekend,
            ...b.months.values,
            ...b.categories.values,
          ].any((v) => v <= 0)) {
            throw const FormatException('Invalid budget in backup');
          }
          data = {...data, ...b.toJson(), 'id': 'main'};
        }
        if (kind == 'accounts') {
          if (data['openingBalance'] is! int ||
              DateTime.tryParse('${data['openingDate']}') == null ||
              data['currency'] != null && data['currency'] != 'INR') {
            throw const FormatException('Invalid tracked account in backup');
          }
          data['number'] = maskAccount('${data['number'] ?? ''}');
        }
        if (kind == 'savingsContributions' &&
            (data['amount'] is! int ||
                (data['amount'] as int) <= 0 ||
                data['goalId'] is! String)) {
          throw const FormatException('Invalid savings contribution in backup');
        }
        if (kind == 'goals' &&
            ((data['target'] as num?) == null ||
                (data['target'] as num) <= 0 ||
                (data['saved'] as num?) == null ||
                (data['saved'] as num) < 0 ||
                DateTime.tryParse(data['date'] as String? ?? '') == null)) {
          throw const FormatException('Invalid goal in backup');
        }
        if (kind == 'recurring' &&
            (![
                  'monthly',
                  'annual',
                  'yearly',
                  'weekly',
                  'quarterly',
                  'half-yearly',
                  'custom',
                ].contains(data['frequency']) ||
                (data['amount'] as num?) == null ||
                (data['amount'] as num) <= 0 ||
                DateTime.tryParse(data['next'] as String? ?? '') == null)) {
          throw const FormatException('Invalid recurring payment in backup');
        }
        if ({'wishlist', 'avoided', 'splits', 'settlements'}.contains(kind) &&
            (data['amount'] is! int || (data['amount'] as int) <= 0)) {
          throw const FormatException('Invalid feature amount in backup');
        }
        if (kind == 'splits' &&
            (data['balances'] is! Map ||
                (data['balances'] as Map).values.any((v) => v is! int))) {
          throw const FormatException('Invalid split balances in backup');
        }
        if (kind == 'dailyBudgets' &&
            (data['limit'] is! int || (data['limit'] as int) < 0)) {
          throw const FormatException('Invalid historical daily limit');
        }
        (staged[kind] ??= {})[data['id'] as String] = data;
      }
    }
    await db.transaction(() async {
      for (final group in staged.entries) {
        for (final record in group.value.entries) {
          await _write(group.key, record.key, record.value);
          final syncable =
              {
                'categories',
                'budgets',
                'goals',
                'recurring',
              }.contains(group.key) ||
              featureSheets.containsKey(group.key) ||
              group.key == 'entries' &&
                  (record.value['status'] == 'confirmed' ||
                      record.value['deleted'] == true);
          if (syncable && !demo) {
            final id = '${group.key}:${record.key}';
            await _write('queue', id, {
              'id': id,
              'kind': group.key,
              'recordId': record.key,
              'attempts': 0,
              'error': '',
              'updated': DateTime.now().toUtc().toIso8601String(),
            });
          }
        }
      }
    });
    await updateSettings({'featuresVersion': 0});
    await reload();
  }

  String exportJson() => jsonEncode({
    'version': 1,
    'exported': DateTime.now().toUtc().toIso8601String(),
    'documents': documents.map(
      (k, v) => MapEntry(k, k == 'settings' || k == 'queue' ? {} : v),
    ),
  });
  @override
  void dispose() {
    unawaited(db.close());
    super.dispose();
  }
}
