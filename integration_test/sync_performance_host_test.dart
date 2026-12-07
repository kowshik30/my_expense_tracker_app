import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

import '../test/sync_test.dart' show FakeGoogle;

void main() {
  test('measure initial and unchanged sync with synthetic transport', () async {
    final results = <Map<String, Object?>>[];
    for (final count in [1000, 10000, 50000]) {
      final store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await store.open();
      // Isolate synchronization cost from data generation and SQL loading.
      store.entries.addAll(
        List.generate(
          count,
          (i) => Entry(
            id: 'sync-benchmark-$i',
            amount: 10000,
            merchant: 'Synthetic',
          ),
        ),
      );
      await store.updateSettings({'spreadsheetId': 'synthetic-sheet'});
      final google = FakeGoogle(store);
      final initial = Stopwatch()..start();
      await google.sync();
      initial.stop();
      expect(google.remote.length, count);
      final unchanged = Stopwatch()..start();
      await google.sync();
      unchanged.stop();
      expect(google.remote.length, count);
      results.add({
        'transactions': count,
        'initialSyncMs': initial.elapsedMilliseconds,
        'unchangedSyncMs': unchanged.elapsedMilliseconds,
        'processRssBytes': ProcessInfo.currentRss,
      });
      google.dispose();
      store.dispose();
    }
    final out = File('artifacts/final-upgrade/sync-performance-host.json');
    await out.parent.create(recursive: true);
    await out.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'environment': 'Linux host Flutter test VM, in-memory DB, DemoCipher, zero-latency fake Sheets transport; no network or Google quota measurement',
        'measurements': results,
      }),
    );
  }, timeout: const Timeout(Duration(minutes: 8)));
}
