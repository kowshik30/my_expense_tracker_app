import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/action_error.dart';
import 'package:my_expense_tracker/core/services/google_service.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';

void main() {
  test('missing OAuth configuration has an actionable message', () {
    final message = actionErrorMessage(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.clientConfigurationError,
        description: 'serverClientId must be provided on Android',
      ),
    );
    expect(message, contains('OAuth client ID'));
    expect(message, contains('rebuild'));
    expect(message, contains('SMS still work'));
  });

  test(
    'spreadsheet creation without connection does not initialize Google',
    () async {
      final store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await store.open();
      final google = GoogleService(store);
      try {
        await expectLater(
          google.createSpreadsheet(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('Connect Google for Sheets'),
            ),
          ),
        );
        expect(store.settings['spreadsheetId'], isNull);
      } finally {
        google.dispose();
        store.dispose();
      }
    },
  );
}
