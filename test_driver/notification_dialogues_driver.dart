import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final permission = await Process.run(
    Platform.environment['ANDROID_ADB'] ?? 'adb',
    [
      '-s',
      Platform.environment['ANDROID_SERIAL'] ?? 'emulator-5556',
      'shell',
      'pm',
      'grant',
      'com.example.my_expense_tracker.preview',
      'android.permission.POST_NOTIFICATIONS',
    ],
  );
  if (permission.exitCode != 0) {
    throw StateError(
      'Could not grant notifications to isolated preview app: ${permission.stderr}',
    );
  }
  await integrationDriver(
    responseDataCallback: (data) async {
      final file = File(
        'artifacts/notification-dialogues/android-results.json',
      );
      await file.parent.create(recursive: true);
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(data),
      );
    },
  );
}
