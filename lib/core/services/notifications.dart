import 'dart:io';

import 'background.dart';
import 'finance_tools.dart';

import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../database/app_database.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../shared/repositories/ledger_store.dart';
import '../../shared/models/models.dart';
import '../utils/money.dart';
import '../notifications/message_catalog.dart';

class NotificationMessages {
  static const prompts = [
    'Halfway already! Give the wallet a little breathing room.',
    'Three quarters spent. Let the remaining money enjoy a longer stay.',
    'Only a small cushion left. Pause before your next payment.',
    'Budget reached. Your future self votes for a quiet spending day.',
    'Budget crossed. Take a breath and plan the next essential purchase.',
  ];
  static const tamil = [
    'பாதி பட்ஜெட் போயாச்சு நண்பா! கொஞ்சம் நிதானம்.',
    'முக்கால் பட்ஜெட் முடிந்தது! மீதியை பத்திரமாக வை.',
    'இன்னும் கொஞ்சம்தான் இருக்கு. அடுத்த செலவுக்கு முன் யோசி!',
    'பட்ஜெட் முடிந்தது நண்பா. இன்று ஓய்வு கொடு!',
    'பட்ஜெட்டை தாண்டிட்டோம். அடுத்த செலவை திட்டமிடலாம்!',
  ];
  static const tanglish = [
    'Half budget poiduchu da! Wallet-ku konjam rest kudu.',
    'Mukkaal budget mudinjudhu! Michatha guest maadhiri paathuko.',
    'Budget finish line pakkathula! Adakki vaasi nanba.',
    'Budget full! Innikku window shopping podhum nanba.',
    'Budget thaandiyachu! Next expense-ku oru mini meeting podu.',
  ];
  static List<String> get catalog => [
    for (final group in severityMessages) ...group,
    ...categoryMessages,
    ...achievements,
  ];
  static const achievements = [
    'Mass da! Goal complete. Un plan-ku oru salute!',
    'Tea break budget break aagala. Super!',
    'Seven calm spending days. Streak star nee dhaan!',
    'No-spend day complete. Wallet-ku holiday!',
    'Small savings, big confidence. Keep going!',
    'Shopping list follow pannita. Smart move!',
    'Subscription review done. Money-ku new address savings!',
    'Monthly review complete. Next month ready!',
    'Essential-first spending. Future you says thanks!',
    'Budget-la irukka. Financial discipline loading!',
  ];
  static String render(
    int threshold,
    int spent,
    int limit, {
    String language = 'Tanglish',
    String personality = 'Friendly Tamil',
    String category = 'Budget',
    int variant = 0,
  }) {
    final i = threshold > 100
        ? 4
        : threshold >= 100
        ? 3
        : threshold >= 90
        ? 2
        : threshold >= 75
        ? 1
        : 0;
    final line = personality == 'Professional'
        ? 'Your budget threshold has been reached.'
        : personality == 'Motivational'
        ? 'Every mindful choice helps your next goal.'
        : personality == 'English' || language == 'English'
        ? prompts[i]
        : language == 'Tamil'
        ? tamil[i]
        : severityMessages[i][variant % severityMessages[i].length];
    return line;
  }
}

const notificationCategories = <String, String>{
  'Food': 'food',
  'Snack': 'tea',
  'Groceries': 'groceries',
  'Investment': 'investments',
  'Others': 'other',
};

@pragma('vm:entry-point')
void notificationActionBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = LedgerStore(AppDatabase(), DeviceCipher());
  final notifications = NotificationService();
  try {
    await store.open();
    await notifications.initialize();
    final added = await notifications.applyDetectionAction(
      store,
      response.payload,
      response.actionId,
      response.input,
    );
    if (added != null) {
      if (await FinanceActions(store).matchRecurring(added)) {
        await notifications.refreshReminders(store);
      }
      await notifications.checkBudgets(store, expense: added);
    }
    if (response.id != null) {
      await notifications.plugin.cancel(id: response.id!);
    }
    await const MethodChannel('selavu/device')
        .invokeMethod<void>('smsScanFinished');
  } catch (_) {
    if (notifications.ready && response.id != null) {
      await notifications.show(
        store,
        response.id!,
        'Payment still needs review',
        'Could not add this payment. Try a category again, or reject it.',
        payload: response.payload,
        approval: true,
      );
    }
  } finally {
    store.dispose();
  }
}

String notificationDestination(String? payload) {
  if (payload?.startsWith('entry:') == true) return '/approvals';
  return switch (payload) {
    'reports' => '/reports',
    'subscriptions' => '/subscriptions',
    'tools' => '/tools',
    'wishlist' => '/wishlist',
    'splits' => '/splits',
    'smart-budget' => '/smart-budget',
    _ => '/',
  };
}

class NotificationService {
  final plugin = FlutterLocalNotificationsPlugin();
  bool ready = false;
  Future<void> initialize({void Function(String?, String?)? onOpen}) async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    await plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_stat_selavu'),
        iOS: DarwinInitializationSettings(
          notificationCategories: [
            DarwinNotificationCategory(
              'approval',
              actions: [
                DarwinNotificationAction.plain(
                  'log',
                  'Add',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  'edit',
                  'Edit & Log',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  'reject',
                  'Reject',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  'later',
                  'Review Later',
                  options: {DarwinNotificationActionOption.foreground},
                ),
              ],
            ),
          ],
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveBackgroundNotificationResponse: notificationActionBackground,
      onDidReceiveNotificationResponse: (r) =>
          onOpen?.call(r.payload, r.actionId),
    );
    ready = true;
    final launch = await plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      onOpen?.call(
        launch?.notificationResponse?.payload,
        launch?.notificationResponse?.actionId,
      );
    }
  }

  Future<bool> requestPermission() async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return await plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true) ??
        false;
  }

  Future<void> enable(LedgerStore store) async {
    if (!ready) await initialize();
    if (!await requestPermission()) {
      throw StateError(
        'Notification permission denied. Enable notifications in Android app settings.',
      );
    }
    await store.updateSettings({'notifications': true});
    await refreshReminders(store);
  }

  Future<bool> permissionGranted() async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return android == null
        ? ready
        : await android.areNotificationsEnabled() ?? false;
  }

  NotificationDetails details({
    bool approval = false,
    bool hidden = false,
    String? body,
  }) => NotificationDetails(
    android: AndroidNotificationDetails(
      approval ? 'expense_transactions_v2' : 'expense_budget_v2',
      approval ? 'Detected transactions' : 'Budget updates',
      channelDescription: 'User-controlled spending updates',
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: body == null ? null : BigTextStyleInformation(body),
      visibility: hidden
          ? NotificationVisibility.private
          : NotificationVisibility.public,
      actions: approval
          ? const [
              AndroidNotificationAction(
                'add_category',
                'Choose category & add',
                showsUserInterface: false,
                cancelNotification: false,
                inputs: [
                  AndroidNotificationActionInput(
                    label: 'Choose category',
                    choices: [
                      'Food',
                      'Snack',
                      'Groceries',
                      'Investment',
                      'Others',
                    ],
                    allowFreeFormInput: false,
                  ),
                ],
              ),
              AndroidNotificationAction(
                'reject',
                'Reject',
                showsUserInterface: false,
                cancelNotification: false,
              ),
            ]
          : null,
    ),
    iOS: DarwinNotificationDetails(
      categoryIdentifier: approval ? 'approval' : null,
    ),
  );
  Future<void> show(
    LedgerStore store,
    int id,
    String title,
    String body, {
    String? payload,
    bool approval = false,
  }) async {
    if (!ready ||
        store.settings['personality'] == 'Silent mode' ||
        store.settings['notifications'] == false) {
      return;
    }
    final hidden = store.settings['hideSensitive'] == true;
    if (approval &&
        payload?.startsWith('entry:') == true &&
        !store.demo &&
        defaultTargetPlatform == TargetPlatform.android) {
      await const MethodChannel('selavu/device')
          .invokeMethod<void>('showCategoryNotification', {
            'id': id,
            'payload': payload,
            'title': title,
            'body': body,
            'hidden': hidden,
          });
      return;
    }
    await plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details(
        approval: approval,
        hidden: hidden,
        body: body,
      ),
      payload: payload,
    );
  }

  Future<Entry?> applyDetectionAction(
    LedgerStore store,
    String? payload,
    String? action,
    String? choice,
  ) async {
    if (payload == null || !payload.startsWith('entry:')) {
      throw StateError('Missing transaction');
    }
    return store.db.transaction(() async {
      await store.reload();
      final entry = store.entries
          .where((e) => e.id == payload.substring(6))
          .firstOrNull;
      if (entry == null ||
          entry.deleted ||
          !['pending', 'later'].contains(entry.status)) {
        return null;
      }
      if (action == 'reject') {
        await store.reject(entry);
        return null;
      }
      final category = notificationCategories[choice];
      if (action != 'add_category' || category == null) {
        throw StateError('Choose one of the five categories');
      }
      final reviewed = entry.copy()..category = category;
      if (category == 'investments') {
        reviewed.type = 'investment';
      } else if (reviewed.type == 'investment') {
        reviewed.type = 'expense';
      }
      await store.approve(reviewed);
      return store.entries.firstWhere((e) => e.id == reviewed.id);
    });
  }

  Future<void> checkBudgets(
    LedgerStore store, {
    DateTime? at,
    Entry? expense,
  }) async {
    if (!ready ||
        store.settings['notifications'] != true ||
        store.settings['personality'] == 'Silent mode') {
      return;
    }
    if (!await permissionGranted()) return;
    final stats = store.stats(at);
    final now = stats.now;
    final periods = <String, (int, int)>{
      if (store.settings['dailyBudgetAlerts'] != false)
        'day:${dayKey(now)}': (
          stats.todaySpent,
          SmartBudget(store, at: now).effective,
        ),
      if (store.settings['monthlyBudgetAlerts'] != false)
        'month:${monthKey(now)}': (
          stats.monthlySpent,
          store.budgets.monthLimit(now),
        ),
      if (store.settings['monthlyBudgetAlerts'] != false)
        for (final c in store.budgets.categories.entries)
          'category:${c.key}:${monthKey(now)}': (
            stats.categories(stats.month)[c.key] ?? 0,
            c.value,
          ),
    };
    for (final p in periods.entries) {
      final (spent, limit) = p.value;
      if (limit <= 0 &&
          !(p.key.startsWith('day:') &&
              store.settings['adaptiveBudget'] == true &&
              expense != null &&
              spent > 0)) {
        continue;
      }
      final reached =
          store.budgets.thresholds
              .where(
                (threshold) => threshold == 101
                    ? spent > limit
                    : spent * 100 >= limit * threshold,
              )
              .toList()
            ..sort();
      final unseen = reached
          .where(
            (threshold) =>
                store.documents['alerts']?.containsKey('${p.key}:$threshold') !=
                true,
          )
          .toList();
      final expenseKey = '${p.key}:expense:${expense?.id}';
      final overLimitExpense =
          p.key.startsWith('day:') &&
          spent > limit &&
          expense != null &&
          expense.confirmed &&
          !expense.deleted &&
          expense.type == 'expense' &&
          dayKey(expense.date) == dayKey(now) &&
          store.documents['expenseAlerts']?.containsKey(expenseKey) != true;
      if (unseen.isEmpty && !overLimitExpense) continue;
      // A large payment can cross several thresholds: send the most relevant
      // alert once and remember every crossed threshold to avoid a burst.
      final threshold = overLimitExpense ? 101 : unseen.last;
      {
        final recent = List<int>.from(
          store.settings['recentMessages'] as List? ?? [],
        );
        final choices = List.generate(
          15,
          (i) => i,
        ).where((i) => !recent.contains(i)).toList();
        final variants = choices[Random().nextInt(choices.length)];
        await show(
          store,
          Random().nextInt(1 << 30),
          p.key.startsWith('day:')
              ? 'Daily budget · ${threshold > 100 ? 'limit crossed' : '$threshold% reached'}'
              : 'Budget · ${threshold > 100 ? 'limit crossed' : '$threshold% reached'}',
          NotificationMessages.render(
            threshold,
            spent,
            limit,
            language: store.settings['language'] as String? ?? 'Tanglish',
            personality:
                store.settings['personality'] as String? ?? 'Friendly Tamil',
            category: p.key.startsWith('day:')
                ? 'Innikki selavu'
                : p.key.split(':').first,
            variant: variants,
          ),
          payload: 'home',
        );
        if (overLimitExpense) {
          await store.put('expenseAlerts', expenseKey, {
            'expenseId': expense.id,
          }, queue: false);
        }
        for (final crossed in unseen) {
          await store.put('alerts', '${p.key}:$crossed', {
            'threshold': crossed,
          }, queue: false);
        }
        await store.updateSettings({
          'recentMessages': [
            ...recent,
            variants,
          ].reversed.take(5).toList().reversed.toList(),
        });
      }
    }
  }

  Future<void> summaries(LedgerStore store, {DateTime? at}) async {
    if (!ready || store.settings['notifications'] != true) return;
    final now = at ?? indiaNow();
    if (now.hour < 21) return;
    final stats = store.stats(now);
    final periods = <String, (DateTime, int)>{
      if (store.settings['dailySummary'] != false)
        'daily:${dayKey(now)}': (DateTime(now.year, now.month, now.day), 1),
      if (now.weekday == 7 && store.settings['weeklySummary'] != false)
        'weekly:${dayKey(now)}': (
          DateTime(now.year, now.month, now.day - 6),
          2,
        ),
      if (now.day == daysInMonth(now) &&
          store.settings['monthlySummary'] != false)
        'monthly:${monthKey(now)}': (DateTime(now.year, now.month), 3),
    };
    for (final period in periods.entries) {
      if (store.documents['summaries']?.containsKey(period.key) == true) {
        continue;
      }
      final rows = stats.period(
        period.value.$1,
        DateTime(now.year, now.month, now.day + 1),
      );
      final spent = stats.spent(rows);
      final income = rows
          .where((e) => e.type == 'income')
          .fold<int>(0, (s, e) => s + e.amount);
      await show(
        store,
        period.value.$2,
        '${period.key.split(':').first} financial summary',
        'Income ${Money.formatPaise(income)} · Spending ${Money.formatPaise(spent)} · Net ${Money.formatPaise(income - spent)}. ${spent <= store.budgets.dayLimit(now) && period.value.$2 == 1 ? NotificationMessages.achievements[4] : 'Open your report for category and budget details.'}',
        payload: 'reports',
      );
      await store.put('summaries', period.key, {
        'delivered': true,
      }, queue: false);
    }
  }

  Future<void> schedule(
    LedgerStore store,
    int id,
    String title,
    String body,
    DateTime wallTime, {
    DateTimeComponents? repeat,
    String? payload,
  }) async {
    if (!ready ||
        store.settings['notifications'] == false ||
        store.settings['personality'] == 'Silent mode') {
      return;
    }
    final date = tz.TZDateTime(
      tz.local,
      wallTime.year,
      wallTime.month,
      wallTime.day,
      wallTime.hour,
      wallTime.minute,
    );
    if (date.isBefore(tz.TZDateTime.now(tz.local))) return;
    final hidden = store.settings['hideSensitive'] == true;
    await plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: date,
      notificationDetails: details(hidden: hidden, body: body),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: repeat,
      payload: payload,
    );
  }

  Future<void> smartBudgetRecommendation(LedgerStore store) async {
    final now = indiaNow();
    final key = dayKey(now);
    if (!ready ||
        now.hour < 8 ||
        store.settings['smartBudgetRecommendations'] != true ||
        store.settings['notifications'] != true ||
        store.settings['personality'] == 'Silent mode' ||
        !await permissionGranted() ||
        store.documents['smartBudgetAlerts']?.containsKey(key) == true) {
      return;
    }
    final budget = SmartBudget(store);
    await show(
      store,
      500001,
      'Today’s recommended budget',
      featureMessage(
        store,
        'smart',
        amount: budget.recommended,
        days: budget.days,
      ),
      payload: 'smart-budget',
    );
    await store.put('smartBudgetAlerts', key, {
      'delivered': true,
    }, queue: false);
  }

  Future<void> refreshReminders(LedgerStore store) async {
    if (!ready) return;
    await plugin.cancelAllPendingNotifications();
    if (!store.demo) {
      await configureSmartBudgetBackground(
        store.settings['smartBudgetRecommendations'] == true &&
            store.settings['notifications'] == true &&
            store.settings['personality'] != 'Silent mode',
      );
    }
    final now = indiaNow();
    final daily = DateTime(
      now.year,
      now.month,
      now.day,
      21,
    ).add(Duration(days: now.hour >= 21 ? 1 : 0));
    if (store.settings['dailySummary'] != false) {
      await schedule(
        store,
        1,
        'Daily expense review',
        'Open your report to review today’s income, spending, and budget.',
        daily,
        repeat: DateTimeComponents.time,
        payload: 'reports',
      );
    }
    final sunday = daily.add(Duration(days: (7 - daily.weekday) % 7));
    if (store.settings['weeklySummary'] != false) {
      await schedule(
        store,
        2,
        'Weekly expense review',
        'Your weekly report is ready to calculate from your ledger.',
        sunday,
        repeat: DateTimeComponents.dayOfWeekAndTime,
        payload: 'reports',
      );
    }
    final monthEnd = DateTime(now.year, now.month + 1, 0, 21);
    if (store.settings['monthlySummary'] != false) {
      await schedule(
        store,
        3,
        'Month-end budget review',
        'Review monthly spending, income, savings, and your next budget.',
        monthEnd.isAfter(now)
            ? monthEnd
            : DateTime(now.year, now.month + 2, 0, 21),
        payload: 'reports',
      );
    }
    for (final r
        in store
            .list('recurring')
            .where((r) => r['status'] == 'active' && r['deleted'] != true)) {
      final emi = '${r['kind']}'.contains('emi');
      if (store.settings[emi ? 'emiReminders' : 'subscriptionReminders'] ==
              false ||
          r['reminder'] == 'off') {
        continue;
      }
      final date = DateTime.tryParse('${r['next']}');
      if (date == null) continue;
      for (final value in '${r['reminder'] ?? '1'}'.split(',')) {
        final days = int.tryParse(value) ?? 1;
        final due = DateTime(
          date.year,
          date.month,
          date.day,
          9,
        ).subtract(Duration(days: days));
        await schedule(
          store,
          100 + ("rec:${r['id']}:$days".hashCode.abs() % 90000),
          emi ? 'Upcoming EMI' : 'Upcoming payment',
          featureMessage(
            store,
            emi ? 'emi' : 'subscription',
            name: '${r['name']}',
            amount: r['amount'] as int,
            days: days,
          ),
          due,
          payload: 'subscriptions',
        );
      }
    }
    if (store.settings['cooldownReminders'] != false) {
      for (final r
          in store
              .list('wishlist')
              .where((r) => r['status'] == 'active' && r['deleted'] != true)) {
        final due = DateTime.tryParse('${r['due']}');
        if (due == null) continue;
        await schedule(
          store,
          200000 + ('${r['id']}'.hashCode.abs() % 100000),
          'Still want it?',
          featureMessage(
            store,
            'cooldown',
            name: '${r['name']}',
            amount: r['amount'] as int,
          ),
          due,
          payload: 'wishlist',
        );
      }
    }
    if (store.settings['settlementReminders'] == true) {
      for (final pair in FinanceActions(
        store,
      ).balances.entries.where((e) => e.value != 0)) {
        final due = DateTime(
          now.year,
          now.month,
          now.day,
          18,
        ).add(Duration(days: now.hour >= 18 ? 1 : 0));
        final name =
            store.documents['contacts']?[pair.key]?['name'] as String? ??
            'Contact';
        await schedule(
          store,
          400000 + (pair.key.hashCode.abs() % 100000),
          'Settlement reminder',
          featureMessage(
            store,
            'settlement',
            name: name,
            amount: pair.value.abs(),
          ),
          due,
          repeat: DateTimeComponents.dayOfWeekAndTime,
          payload: 'splits',
        );
      }
    }
    if (Platform.isIOS &&
        store.settings['smartBudgetRecommendations'] == true) {
      final tomorrow = DateTime(
        now.year,
        now.month,
        now.day,
        8,
      ).add(Duration(days: now.hour >= 8 ? 1 : 0));
      await schedule(
        store,
        500001,
        'Review today’s budget',
        featureMessage(
          store,
          'smart',
          amount: SmartBudget(store).recommended,
          days: SmartBudget(store).days,
        ),
        tomorrow,
        payload: 'smart-budget',
      );
    }
  }
}

String featureMessage(
  LedgerStore store,
  String kind, {
  String name = '',
  int amount = 0,
  int days = 0,
}) {
  final money = Money.formatPaise(amount);
  final language = store.settings['language'] as String? ?? 'Tanglish';
  if (language == 'Tamil') {
    return switch (kind) {
      'subscription' => '$name புதுப்பிப்பு $days நாட்களில். தொகை $money.',
      'emi' =>
        '$name தவணைக்கு $money தயார் செய்யுங்கள். $days நாட்களில் நினைவூட்டல்.',
      'cooldown' =>
        '$name இன்னும் வேண்டுமா? $money செலவை மீண்டும் யோசியுங்கள்.',
      'settlement' => '$name உடன் $money கணக்கை சரிபாருங்கள்.',
      _ =>
        'இன்றைய பரிந்துரைக்கப்பட்ட பட்ஜெட் $money. மாதத்தில் இன்னும் $days நாட்கள்.',
    };
  }
  if (language == 'English') {
    return switch (kind) {
      'subscription' =>
        '$name: $money due in $days days. Confirm only after payment.',
      'emi' => '$name EMI: $money due in $days days. Keep room in your plan.',
      'cooldown' => 'Still want $name? Reconsider the $money purchase.',
      'settlement' => 'Review your $money settlement with $name.',
      _ => 'Recommended today: $money. $days days remain this month.',
    };
  }
  final variants = switch (kind) {
    'subscription' => [
      'Dei, $name renewal $days naal-la varudhu. $money ready-aa?',
      '$name-ku $money pogudhu. Ellathayum use panriya?',
    ],
    'emi' => [
      '$name EMI vara pogudhu da. $money wallet-la ready pannu!',
      'EMI-ku $money reserve pannu nanba. $days naal dhaan!',
    ],
    'cooldown' => [
      '$name innum venuma da? $money selavu yosichu paaru!',
      'Offer mudinjirukkalam, aana $money un kitta safe-ah irukku!',
    ],
    'settlement' => [
      '$name: $money settlement nyabagam irukka? Friendship vera, settlement vera!',
      '$name-oda $money kanakku pending da. Oru review podu!',
    ],
    _ => [
      'Dei, innikku $money dhaan budget. Paathu selavu pannuda!',
      'Maasam mudiya $days naal irukku da. $money allowance-la wallet-a kaapathu!',
    ],
  };
  return variants[Random().nextInt(variants.length)];
}
