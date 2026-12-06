import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:my_expense_tracker/app.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/features/receipts/presentation/receipt_scanner.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/widgets/common.dart';

class DeniedReceiptDevice extends ReceiptDevice {
  @override
  Future<XFile?> pick(ImageSource source) async =>
      throw PlatformException(code: 'camera_access_denied');
}

void main() {
  test('receipt crop and rotate keep image processing on-device', () {
    final bytes = Uint8List.fromList(
      image.encodePng(image.Image(width: 100, height: 200)),
    );
    final cropped = image.decodeImage(
      transformReceipt({
        'bytes': bytes,
        'left': .1,
        'right': .1,
        'top': .1,
        'bottom': .1,
      }),
    )!;
    expect(cropped.width, 80);
    expect(cropped.height, 160);
    final rotated = image.decodeImage(
      transformReceipt({'bytes': bytes, 'rotate': true}),
    )!;
    expect(rotated.width, 200);
    expect(rotated.height, 100);
  });
  testWidgets(
    'camera permission denial leaves the ledger untouched and shows recovery guidance',
    (tester) async {
      final store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
      await store.open();
      await store.updateSettings({'onboarded': true});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [ledgerProvider.overrideWith((ref) async => store)],
          child: const MyExpenseTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        openPage(
          tester.element(find.byType(NavigationBar)),
          ReceiptScannerPage(device: DeniedReceiptDevice()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Camera or gallery unavailable. Check permission, or use manual entry.',
        ),
        findsOneWidget,
      );
      expect(store.entries, isEmpty);
      expect(store.list('receipts'), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      store.dispose();
    },
  );
}
