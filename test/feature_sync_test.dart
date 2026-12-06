import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/finance_tools.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

class FeatureSheetsFake extends GoogleService {
  FeatureSheetsFake(super.store, this.tables);
  final Map<String, List<List<Object?>>> tables;
  bool offline = false, loseAck = false;
  final added = <String>[];
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String url, {
    Object? body,
    bool background = false,
  }) async {
    if (offline) throw StateError('Offline');
    if (method == 'GET' && url.contains('?fields=')) {
      return {
        'sheets': [
          for (final tab in tables.keys)
            {
              'properties': {'title': tab},
            },
        ],
      };
    }
    if (method == 'GET') {
      final range = Uri.decodeComponent(url.split('/values/').last);
      final tab = range.split('!').first.replaceAll("'", '');
      return {'values': tables[tab] ?? []};
    }
    if (url.endsWith(':batchUpdate')) {
      for (final r in (body as Map)['requests'] as List) {
        final name = r['addSheet']['properties']['title'] as String;
        added.add(name);
        tables.putIfAbsent(name, () => []);
      }
      return {};
    }
    return {};
  }

  @override
  Future<void> batchValues(
    String id,
    Map<String, List<List<Object?>>> ranges, {
    bool background = false,
  }) async {
    if (offline) throw StateError('Offline');
    var wroteData = false;
    for (final entry in ranges.entries) {
      final tab = entry.key.split('!').first.replaceAll("'", '');
      final row = int.parse(RegExp(r'A(\d+)').firstMatch(entry.key)![1]!);
      if (row == 1) continue;
      wroteData = true;
      final data = tables.putIfAbsent(tab, () => []);
      for (var i = 0; i < entry.value.length; i++) {
        while (data.length <= row - 2 + i) {
          data.add([]);
        }
        data[row - 2 + i] = entry.value[i];
      }
    }
    if (loseAck && wroteData) {
      loseAck = false;
      throw StateError('Lost acknowledgment');
    }
  }
}

void main() {
  late LedgerStore store;
  late FeatureSheetsFake google;
  late Map<String, List<List<Object?>>> tables;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    tables = {
      'User Notes': [
        ['do not overwrite'],
      ],
    };
    google = FeatureSheetsFake(store, tables);
  });
  tearDown(() {
    google.dispose();
    store.dispose();
  });
  test(
    'missing feature tabs are created once and unrelated data is preserved',
    () async {
      await store.put('contacts', 'a', {'name': 'Friend'});
      await google.syncFeatureTabs('sheet');
      expect(google.added.toSet(), featureSheets.values.toSet());
      expect(tables['User Notes']!.single.single, 'do not overwrite');
      await google.syncFeatureTabs('sheet');
      expect(google.added.length, featureSheets.length);
      expect(tables['Contacts']!.length, 1);
    },
  );
  test(
    'offline writes retry without duplicate rows after lost acknowledgment',
    () async {
      await store.put('wishlist', 'w', {
        'name': 'Shoes',
        'amount': 100000,
        'status': 'active',
        'imageId': 'private-image',
      });
      google.offline = true;
      await expectLater(google.syncFeatureTabs('sheet'), throwsStateError);
      expect(store.documents['queue']!.containsKey('wishlist:w'), true);
      google.offline = false;
      google.loseAck = true;
      await expectLater(google.syncFeatureTabs('sheet'), throwsStateError);
      expect(tables['Wishlist']!.length, 1);
      await google.syncFeatureTabs('sheet');
      await google.syncFeatureTabs('sheet');
      expect(tables['Wishlist']!.length, 1);
      expect(jsonEncode(tables['Wishlist']), isNot(contains('private-image')));
      expect(store.documents['queue']!.containsKey('wishlist:w'), false);
    },
  );
  test('feature records restore on another device including deletion tombstones and settlements', () async {
    await store.put('contacts', 'c', {'name': 'Friend'});
    await store.put('splits', 's', {
      'name': 'Dinner',
      'amount': 120000,
      'balances': {'c': 80000},
    });
    await store.put('settlements', 'p', {
      'splitId': 's',
      'contact': 'c',
      'amount': 40000,
      'date': '2026-12-06',
    });
    await store.put('avoided', 'a', {
      'name': 'Old purchase',
      'amount': 100000,
      'deleted': true,
    });
    await google.syncFeatureTabs('sheet');
    final other = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await other.open();
    final otherGoogle = FeatureSheetsFake(other, tables);
    try {
      await otherGoogle.syncFeatureTabs('sheet');
      expect(other.documents['contacts']!['c']!['name'], 'Friend');
      expect(FinanceActions(other).balances['c'], 40000);
      expect(other.documents['avoided']!['a']!['deleted'], true);
      expect(tables['Split Expenses']!.length, 1);
    } finally {
      otherGoogle.dispose();
      other.dispose();
    }
  });
  test(
    'external edits and unsynced local edits are surfaced as conflicts',
    () async {
      await store.put('contacts', 'c', {'name': 'Original'});
      await google.syncFeatureTabs('sheet');
      final metadata = Map<String, dynamic>.from(
        jsonDecode(tables['Contacts']!.single[5] as String) as Map,
      )..['name'] = 'Other device';
      tables['Contacts']!.single[5] = jsonEncode(metadata);
      await store.put('contacts', 'c', {'name': 'Local edit'});
      await expectLater(google.syncFeatureTabs('sheet'), throwsStateError);
      expect(store.documents['conflicts']!.containsKey('contacts:c'), true);
      expect(store.documents['contacts']!['c']!['name'], 'Local edit');
    },
  );
}
