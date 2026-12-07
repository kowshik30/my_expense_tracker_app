import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:my_expense_tracker/core/database/app_database.dart';
import 'package:my_expense_tracker/core/services/notifications.dart';
import 'package:my_expense_tracker/core/notifications/roman_notifications.dart';
import 'package:my_expense_tracker/shared/repositories/ledger_store.dart';
import 'package:my_expense_tracker/shared/models/models.dart';

class SchedulingNotifications extends NotificationService {
  final records = <(String?, DateTime)>[];
  SchedulingNotifications() {
    ready = true;
  }
  @override
  Future<void> schedule(
    LedgerStore store,
    int id,
    String title,
    String body,
    DateTime wallTime, {
    DateTimeComponents? repeat,
    String? payload,
  }) async {
    if (store.settings['notifications'] == false ||
        store.settings['personality'] == 'Silent mode') {
      return;
    }
    records.add((payload, wallTime));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  late LedgerStore store;
  late SchedulingNotifications service;
  setUp(() async {
    store = LedgerStore(AppDatabase.inMemory(), DemoCipher());
    await store.open();
    service = SchedulingNotifications();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          (call) async => null,
        );
    await store.updateSettings({'notifications': true});
  });
  tearDown(() {
    store.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          null,
        );
  });
  test(
    'new reminder groups honor individual toggles and recurring lead times',
    () async {
      final next = indiaNow().add(const Duration(days: 12));
      await store.put('recurring', 'sub', {
        'name': 'OTT',
        'amount': 50000,
        'status': 'active',
        'next': dayKey(next),
        'reminder': '7,3,1,0',
      });
      await store.put('recurring', 'emi', {
        'name': 'Car',
        'amount': 500000,
        'kind': 'vehicle-emi',
        'status': 'active',
        'next': dayKey(next),
        'reminder': '1',
      });
      await store.put('wishlist', 'w', {
        'name': 'Watch',
        'amount': 100000,
        'status': 'active',
        'due': next.toIso8601String(),
      });
      await service.refreshReminders(store);
      expect(service.records.where((r) => r.$1 == 'subscriptions').length, 5);
      expect(service.records.where((r) => r.$1 == 'wishlist').length, 1);
      expect(
        service.records.any(
          (r) =>
              r.$1 == 'subscriptions' &&
              sameDay(r.$2, next.subtract(const Duration(days: 7))),
        ),
        true,
      );
      await store.updateSettings({
        'subscriptionReminders': false,
        'emiReminders': false,
        'cooldownReminders': false,
      });
      service.records.clear();
      await service.refreshReminders(store);
      expect(
        service.records.any(
          (r) => ['subscriptions', 'wishlist'].contains(r.$1),
        ),
        false,
      );
    },
  );
  test('feature messages localize dynamic names and amounts', () async {
    await RomanNotifications.load();
    for (final language in ['ta_latn', 'kn_latn', 'hi_latn', 'te_latn', 'en']) {
      await store.updateSettings({'notificationLanguage': language});
      final message = featureMessage(
        store,
        'subscription',
        name: 'Netflix',
        amount: 250000,
        days: 3,
      );
      expect(message, contains('Netflix'));
      expect(message, contains('2500.00'));
      expect(RomanNotifications.valid(message), isTrue);
    }
  });
}
