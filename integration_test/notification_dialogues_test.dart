import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/notifications/roman_notifications.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';
import 'package:my_expense_tracker/shared/models/models.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android posts different authored spending dialogues with friendly emojis in five languages',
    (tester) async {
      final store = LedgerStore(
        AppDatabase.inMemory(),
        DemoCipher(),
        demo: true,
      );
      await store.open();
      await store.updateSettings({
        'notifications': true,
        'monthlyBudgetAlerts': false,
        'notificationPersonality': 'Professional',
        'notificationEmojis': true,
      });
      final service = NotificationService();
      await service.initialize();
      // Flutter drive reinstalls the preview package. Allow its driver to grant
      // the permission after installation, without an interactive OS dialog.
      for (
        var attempt = 0;
        attempt < 40 && !await service.permissionGranted();
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      expect(
        await service.permissionGranted(),
        isTrue,
        reason: 'Grant POST_NOTIFICATIONS to the isolated preview package before this test',
      );
      await service.plugin.cancelAll();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: Text('Isolated notification dialogue test')),
          ),
        ),
      );
      final results = <Map<String, Object?>>[];
      for (final language in [
        'en',
        'ta_latn',
        'kn_latn',
        'hi_latn',
        'te_latn',
      ]) {
        await store.updateSettings({'notificationLanguage': language});
        final lines = <String>[];
        for (var i = 0; i < 2; i++) {
          final entry = Entry(
            id: 'native-$language-$i',
            amount: 110001,
            date: indiaNow(),
          );
          await store.save(entry);
          await service.checkBudgets(store, expense: entry);
          await tester.pump(const Duration(milliseconds: 300));
          final history =
              (store.settings['budgetDialogueRecentIds'] as Map)[language]
                  as List;
          final chosen = RomanNotifications.templates.singleWhere(
            (t) => t['id'] == history.last,
          );
          final active = await service.plugin.getActiveNotifications();
          final shown = active
              .where(
                (n) =>
                    n.body ==
                    RomanNotifications.messageBody(
                      chosen['message'] as String,
                      'expense_over_limit',
                      store.settings,
                    ),
              )
              .toList();
          expect(shown, hasLength(1));
          expect(shown.single.title, 'My Expense Tracker');
          lines.add(shown.single.body!);
          await tester.pump(const Duration(seconds: 1));
        }
        expect(lines.toSet(), hasLength(2));
        results.add({'language': language, 'verifiedAndroidBodies': lines});
      }
      binding.reportData = {
        'postedNotifications': 10,
        'languages': results,
        'scope': 'Isolated preview app; synthetic in-memory ledger; real Android notification service',
      };
      await tester.pumpWidget(const SizedBox.shrink());
      store.dispose();
    },
  );
}
