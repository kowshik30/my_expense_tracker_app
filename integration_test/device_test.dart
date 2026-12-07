import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native cipher roundtrips and rejects authenticated-ciphertext tampering',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: Text('Device integration test'))),
        ),
      );
      await tester.pumpAndSettle();
      final cipher = DeviceCipher();
      const synthetic = 'Synthetic transaction: INR 123.45 at Test Merchant';
      final encrypted = await cipher.encrypt(synthetic);
      expect(encrypted, isNot(contains('Test Merchant')));
      expect(await cipher.decrypt(encrypted), synthetic);
      final tampered =
          '${encrypted.substring(0, 10)}${encrypted[10] == 'A' ? 'B' : 'A'}${encrypted.substring(11)}';
      await expectLater(
        cipher.decrypt(tampered),
        throwsA(isA<PlatformException>()),
      );
    },
  );
  testWidgets(
    'mobile ledger encrypts SQL payloads and preserves approval boundaries',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: Text('Device integration test'))),
        ),
      );
      await tester.pumpAndSettle();
      final store = LedgerStore(AppDatabase.inMemory(), DeviceCipher());
      try {
        await store.open();
        final e = Entry(
          amount: 12345,
          merchant: 'Synthetic Test Merchant',
          status: 'pending',
        );
        await store.save(e);
        expect(store.stats().monthlySpent, 0);
        final row = await store.db
            .customSelect("SELECT payload FROM records WHERE kind='entries'")
            .getSingle();
        expect(
          row.read<String>('payload'),
          isNot(contains('Synthetic Test Merchant')),
        );
        await store.approve(e);
        expect(store.stats().monthlySpent, 12345);
      } finally {
        store.dispose();
      }
    },
  );
}
