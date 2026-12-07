import '../../shared/models/models.dart';

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../database/app_database.dart';
import '../../shared/repositories/ledger_store.dart';
import 'google_service.dart';
import 'notifications.dart';
import 'sms_service.dart';
import 'finance_tools.dart';
import '../utils/money.dart';

import 'package:flutter/services.dart';

@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    final store = LedgerStore(AppDatabase(), DeviceCipher());
    GoogleService? google;
    try {
      await store.open();
      final smsTask = task == 'selavu.sms';
      final smartTask = task == 'selavu.smartBudget';
      if (smartTask
          ? store.settings['smartBudgetRecommendations'] != true
          : smsTask
          ? store.settings['smsEnabled'] != true
          : store.settings['background'] != true) {
        return true;
      }
      final notifications = NotificationService();
      await notifications.initialize();
      if (smartTask) {
        await notifications.smartBudgetRecommendation(store);
        return true;
      }
      store.onDetected = (entry) => notifications.show(
        store,
        entry.id.hashCode.abs() % 100000 + 500,
        'New transaction to review',
        '${entry.merchant}: ${Money.formatPaise(entry.amount)}. Choose Food, Snack, Groceries, Investment or Others below to add, or Reject.',
        payload: 'entry:${entry.id}',
        approval: true,
      );
      google = GoogleService(store);
      if (!smsTask &&
          google.sheetsConnected &&
          store.settings['spreadsheetId'] != null) {
        try {
          await google.sync(background: true);
        } catch (_) {
          await store.updateSettings({
            'syncError': 'Background synchronization needs network or renewed authorization.',
          });
        }
      }
      if (!smsTask && store.settings['gmailEnabled'] == true) {
        try {
          await google.scanGmail(background: true);
        } catch (_) {
          await store.updateSettings({
            'emailError': 'Background Gmail scanning needs network or renewed authorization.',
          });
        }
      }
      if (Platform.isAndroid && store.settings['smsEnabled'] == true) {
        await SmsService.scan(store, automatic: true);
        await const MethodChannel('selavu/device')
            .invokeMethod<void>('smsScanFinished');
      }
      await notifications.checkBudgets(store);
      await notifications.smartBudgetRecommendation(store);
      await notifications.summaries(store);
      await notifications.refreshReminders(store);
      if (Platform.isAndroid) {
        final stats = store.stats(),
            visible = store.settings['widgetDetails'] == true;
        await const MethodChannel(
          'selavu/device',
        ).invokeMethod<void>('updateWidget', {
          'theme': store.settings['theme'] ?? 'Light',
          'day': dayKey(stats.now),
          'today': visible
              ? 'Today: ${Money.formatPaise(stats.todaySpent)}'
              : 'Open My Expense Tracker',
          'remaining': visible
              ? 'Remaining: ${Money.formatPaise(SmartBudget(store).effective - stats.todaySpent)}'
              : 'Financial details hidden',
          'monthly': visible
              ? 'Calendar month: ${Money.formatPaise(stats.monthlySpent)}'
              : 'Financial details hidden',
          'monthRemaining': visible
              ? 'Cycle remaining: ${Money.formatPaise(SmartBudget(store).remaining)}'
              : 'Open My Expense Tracker',
        });
      }
      return true;
    } catch (_) {
      try {
        await store.updateSettings({
          'backgroundError': 'Background work needs connectivity, permission, or renewed Google authorization.',
        });
      } catch (_) {}
      return false;
    } finally {
      google?.dispose();
      store.dispose();
    }
  });
}

Future<void> configureBackground(bool enabled) async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  await Workmanager().initialize(backgroundDispatcher);
  if (!enabled) {
    await Workmanager().cancelByUniqueName('selavu.periodic');
    return;
  }
  await Workmanager().registerPeriodicTask(
    'selavu.periodic',
    'selavu.refresh',
    frequency: const Duration(hours: 1),
    constraints: Constraints(),
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(minutes: 15),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

Future<void> configureSmsBackground(bool enabled) async {
  if (!Platform.isAndroid) return;
  await Workmanager().initialize(backgroundDispatcher);
  if (!enabled) {
    await Workmanager().cancelByTag('selavu.sms');
    return;
  }
  await Workmanager().registerPeriodicTask(
    'selavu.sms.poll',
    'selavu.sms',
    frequency: const Duration(minutes: 15),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    tag: 'selavu.sms',
  );
}

Future<void> configureSmartBudgetBackground(bool enabled) async {
  if (!Platform.isAndroid) return;
  await Workmanager().initialize(backgroundDispatcher);
  if (!enabled) {
    await Workmanager().cancelByUniqueName('selavu.smartBudget');
    return;
  }
  final now = indiaNow();
  final next = DateTime(
    now.year,
    now.month,
    now.day,
    8,
  ).add(Duration(days: now.hour >= 8 ? 1 : 0));
  await Workmanager().registerPeriodicTask(
    'selavu.smartBudget',
    'selavu.smartBudget',
    frequency: const Duration(days: 1),
    initialDelay: next.difference(now),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}
