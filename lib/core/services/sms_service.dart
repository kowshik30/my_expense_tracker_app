import 'dart:io';

import 'package:flutter/services.dart';

import '../../shared/models/models.dart';
import '../../shared/repositories/ledger_store.dart';
import '../notifications/sms_parser.dart';
import 'background.dart';

class SmsService {
  static const channel = MethodChannel('selavu/device');
  static Future<Map<String, dynamic>> status() async {
    if (!Platform.isAndroid) {
      return {'smsSupported': false, 'smsGranted': false};
    }
    return Map<String, dynamic>.from(
      await channel.invokeMapMethod<String, dynamic>('permissionStatus') ?? {},
    );
  }

  static Future<void> openSettings() async {
    await channel.invokeMethod<void>('openAppSettings');
  }

  static Future<void> enable(LedgerStore store) async {
    if (store.demo) throw StateError('SMS access is disabled in demo mode');
    if (await channel.invokeMethod<bool>('smsSupported') != true) {
      throw StateError(
        'This build has no SMS access. Install the SMS-enabled APK, or paste transaction text.',
      );
    }
    if (await channel.invokeMethod<bool>('requestSms') != true) {
      throw StateError(
        'SMS permission was not granted. Allow SMS in Android app permissions, then try again.',
      );
    }
    await configureSmsBackground(true);
    await channel.invokeMethod<void>('setSmsEnabled', true);
    await store.updateSettings({
      'smsEnabled': true,
      'lastAutomaticSmsScanMs': DateTime.now()
          .subtract(const Duration(minutes: 2))
          .millisecondsSinceEpoch,
    });
    await scan(store, automatic: true);
  }

  static Future<void> disable(LedgerStore store) async {
    if (Platform.isAndroid) {
      await channel.invokeMethod<void>('setSmsEnabled', false);
    }
    await configureSmsBackground(false);
    await store.updateSettings({'smsEnabled': false});
  }

  static Future<int> scan(
    LedgerStore store, {
    int days = 7,
    bool requestPermission = false,
    bool automatic = false,
  }) async {
    if (requestPermission &&
        await channel.invokeMethod<bool>('requestSms') != true) {
      throw StateError(
        'SMS permission denied. Paste or share a transaction instead.',
      );
    }
    if (automatic && store.settings['smsEnabled'] != true) return 0;
    final started = DateTime.now().millisecondsSinceEpoch;
    final since =
        (store.settings['lastAutomaticSmsScanMs'] as int? ?? started - 120000) -
        120000;
    final rows =
        await channel.invokeListMethod<dynamic>('readSms', {
          'days': days,
          if (automatic) 'since': since,
        }) ??
        [];
    var count = 0;
    for (final raw in rows) {
      final r = Map<String, dynamic>.from(raw as Map);
      final parsed =
          SmsTransactionParser(
            amountPattern: store.settings['smsPattern'] as String?,
          ).parse(
            r['body'] as String,
            sender: r['sender'] as String,
            receivedAt: indiaWallTime(
              DateTime.fromMillisecondsSinceEpoch(
                r['date'] as int,
                isUtc: true,
              ),
            ),
          );
      if (parsed == null) continue;
      final detected = parsed.toEntry(
        source: 'sms',
        sourceId: r['id'] as String,
      );
      final entry = Entry.fromJson({
        ...detected.toJson(),
        'id': 'sms:${r['id']}',
      });
      if (!['salary', 'interest'].contains(entry.category)) {
        entry.category = store.suggest(
          entry.merchant,
          sender: entry.bank,
          account: entry.account,
        );
      }
      await store.ingest(entry, notify: automatic);
      count++;
    }
    if (automatic) {
      await store.updateSettings({
        'lastAutomaticSmsScanMs': started,
        'smsError': '',
      });
    }
    return count;
  }
}
