import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'shared/models/models.dart';
import 'shared/repositories/ledger_store.dart';

/// Interactive emulator preview. It never opens the production database.
Future<void> main() async {
  if (kReleaseMode) {
    throw StateError('Use lib/main.dart for production releases.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final store = LedgerStore(AppDatabase.inMemory(), DemoCipher(), demo: true);
  await store.open();
  final now = indiaNow();
  for (final row in [
    ('transport', 'City ride', 18000),
    ('tea', 'Coffee break', 8000),
  ]) {
    await store.save(
      Entry(
        id: 'preview-${row.$1}',
        amount: row.$3,
        category: row.$1,
        merchant: row.$2,
        date: now,
        source: 'demo',
      ),
    );
  }
  await store.updateSettings({
    'onboarded': true,
    'theme': 'Light',
    'notifications': false,
  });
  runApp(
    ProviderScope(
      overrides: [ledgerProvider.overrideWith((ref) async => store)],
      child: const MyExpenseTrackerApp(),
    ),
  );
}
