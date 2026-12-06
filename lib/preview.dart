import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'preview_data.dart';
import 'shared/repositories/ledger_store.dart';

/// Interactive emulator preview. It never opens the production database.
Future<void> main() async {
  if (kReleaseMode) {
    throw StateError('Use lib/main.dart for production releases.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final store = LedgerStore(AppDatabase.inMemory(), DemoCipher(), demo: true);
  await store.open();
  await seedFeaturePreview(store);
  runApp(
    ProviderScope(
      overrides: [ledgerProvider.overrideWith((ref) async => store)],
      child: const MyExpenseTrackerApp(),
    ),
  );
}
