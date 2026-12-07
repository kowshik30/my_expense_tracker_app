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
import '../notifications/message_catalog.dart';
import '../notifications/roman_notifications.dart';
import 'financial_foundation.dart';

class NotificationMessages {
  static const prompts = [
    'Halfway already! Give the wallet a little breathing room.',
    'Three quarters spent. Let the remaining money enjoy a longer stay.',
    'Only a small cushion left. Pause before your next payment.',
    'Budget reached. Your future self votes for a quiet spending day.',
    'Budget crossed. Take a breath and plan the next essential purchase.',
  ];
  static const tamil = tanglish;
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
    await RomanNotifications.load();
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
    String channel = 'budget',
  }) => NotificationDetails(
    android: AndroidNotificationDetails(
      approval
          ? 'expense_transactions_v2'
          : channel == 'budget'
          ? 'expense_budget_v2'
          : 'expense_${channel}_v3',
      approval
          ? 'Detected transactions'
          : switch (channel) {
              'payments' => 'Payment reminders',
              'insights' => 'Financial insights',
              'savings' => 'Savings achievements',
              'reports' => 'Reports',
              'wishlist' => 'Wishlist reminders',
              _ => 'Budget updates',
            },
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
        store.settings['silentMode'] == true ||
        store.settings['notifications'] == false) {
      return;
    }
    if (body.trim().isEmpty) return;
    final urgent = approval || payload == 'home';
    String? approvalSummary;
    if (RomanNotifications.quiet(store.settings, indiaNow(), urgent: urgent)) {
      return;
    }
    if (approval && payload?.startsWith('entry:') == true) {
      final entry = store.entries
          .where((e) => payload == 'entry:${e.id}')
          .firstOrNull;
      if (entry == null ||
          entry.deleted ||
          !['pending', 'later'].contains(entry.status)) {
        return;
      }
      approvalSummary =
          '${RomanNotifications.safe(entry.merchant, fallback: 'Merchant')}: Rs. ${moneyInput(entry.amount)}';
      final copy = RomanNotifications.compose(
        'detection',
        store.settings,
        values: {'amount': entry.amount, 'merchant': entry.merchant},
        recent: List<String>.from(
          store.settings['notificationRecentIds'] as List? ?? [],
        ),
      );
      title = copy.title;
      body = copy.body;
      if (body.isEmpty) return;
      await store.updateSettings({
        'notificationRecentIds': [
          ...List<String>.from(
            store.settings['notificationRecentIds'] as List? ?? [],
          ),
          copy.id,
        ].reversed.take(30).toList().reversed.toList(),
      });
    }
    title = RomanNotifications.safe(title, fallback: 'My Expense Tracker');
    body = RomanNotifications.safe(
      body,
      fallback: 'Open My Expense Tracker to review your recorded finances.',
      emojis: store.settings['notificationEmojis'] == true,
    );
    if (!urgent) {
      final minutes =
          store.settings['notificationCooldownMinutes'] as int? ?? 0;
      final last = DateTime.tryParse(
        '${store.settings['lastOtherNotification']}',
      );
      if (minutes > 0 &&
          last != null &&
          DateTime.now().toUtc().difference(last).inMinutes < minutes) {
        return;
      }
      await store.updateSettings({
        'lastOtherNotification': DateTime.now().toUtc().toIso8601String(),
      });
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
            'summary': approvalSummary,
            'hidden': hidden,
            'requiresUnlock':
                store.settings['pinEnabled'] == true ||
                store.settings['biometric'] == true,
            'choices': [
              for (final id in List<String>.from(
                store.settings['quickApprovalCategories'] as List? ??
                    ['food', 'tea', 'groceries', 'investments', 'other'],
              ).take(5))
                {
                  'id': id,
                  'label': RomanNotifications.safe(
                    const {
                          'food': 'Food',
                          'tea': 'Snack',
                          'groceries': 'Groceries',
                          'investments': 'Investment',
                          'other': 'Others',
                        }[id] ??
                        store.categories[id] ??
                        id,
                    fallback: 'Others',
                  ),
                },
            ],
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
        channel: payload == 'reports'
            ? 'reports'
            : payload == 'wishlist'
            ? 'wishlist'
            : payload == 'subscriptions' || payload == 'splits'
            ? 'payments'
            : payload == 'smart-budget'
            ? 'insights'
            : 'budget',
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
      if (store.settings['pinEnabled'] == true ||
          store.settings['biometric'] == true) {
        throw StateError(
          'Unlock My Expense Tracker to review this transaction',
        );
      }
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
      final configured = List<String>.from(
        store.settings['quickApprovalCategories'] as List? ??
            ['food', 'tea', 'groceries', 'investments', 'other'],
      );
      final custom = choice?.startsWith('category:') == true
          ? choice!.substring(9)
          : null;
      final category =
          custom != null &&
              configured.contains(custom) &&
              store.categories.containsKey(custom)
          ? custom
          : notificationCategories[choice];
      if (action != 'add_category' || category == null) {
        throw StateError('Choose one of the five categories');
      }
      final reviewed = entry.copy()..category = category;
      if (category == 'investments') {
        reviewed.type =
            reviewed.cashDirection == 'in' ||
                reviewed.type == 'income' ||
                reviewed.type == 'redemption'
            ? 'redemption'
            : 'investment';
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
        store.settings['silentMode'] == true ||
        store.settings['personality'] == 'Silent mode') {
      return;
    }
    if (!await permissionGranted()) return;
    await RomanNotifications.load();
    final stats = store.stats(at);
    final now = stats.now;
    if (RomanNotifications.quiet(store.settings, now, urgent: true)) return;
    final periods = <String, (int, int)>{
      if (store.settings['dailyBudgetAlerts'] != false)
        'day:${dayKey(now)}': (
          FinancialLedger(store).daySpent(now),
          SmartBudget(store, at: now).effective,
        ),
      if (store.settings['monthlyBudgetAlerts'] != false)
        (store.budgets.cycleStartDay == 1
            ? 'month:${monthKey(now)}'
            : 'cycle:${store.budgets.cycle(now).key}'): (
          FinancialLedger(store).cycleSpent(now),
          store.budgets.monthLimit(store.budgets.cycle(now).start),
        ),
      if (store.settings['monthlyBudgetAlerts'] != false)
        for (final c in store.budgets.categories.entries)
          'category:${c.key}:${store.budgets.cycle(now).key}': (
            FinancialLedger(store).categorySpent(c.key, now),
            c.value,
          ),
      if (store.settings['monthlyBudgetAlerts'] != false)
        for (final c in store.budgets.weeklyCategories.entries)
          'weekly-category:${c.key}:${dayKey(DateTime(now.year, now.month, now.day - now.weekday + 1))}':
              (
                FinancialLedger(store).categorySpent(c.key, now, weekly: true),
                c.value,
              ),
    };
    var delivered = false;
    final ordered = periods.entries.toList()
      ..sort((a, b) {
        int priority(MapEntry<String, (int, int)> p) =>
            p.key.startsWith('day:') &&
                expense != null &&
                p.value.$1 > p.value.$2 &&
                store.settings['repeatedOverspending'] != false
            ? 3
            : p.value.$1 > p.value.$2
            ? 2
            : 1;
        final byPriority = priority(b).compareTo(priority(a));
        return byPriority != 0
            ? byPriority
            : (b.value.$1 / (b.value.$2 == 0 ? 1 : b.value.$2)).compareTo(
                a.value.$1 / (a.value.$2 == 0 ? 1 : a.value.$2),
              );
      });
    for (final p in ordered) {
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
          store.settings['repeatedOverspending'] != false &&
          spent > limit &&
          expense != null &&
          expense.confirmed &&
          !expense.deleted &&
          (expense.type == 'expense' ||
              store.budgets.includeInvestments &&
                  expense.type == 'investment') &&
          dayKey(expense.date) == dayKey(now) &&
          store.documents['expenseAlerts']?.containsKey(expenseKey) != true;
      if (unseen.isEmpty && !overLimitExpense) continue;
      // A large payment can cross several thresholds: send the most relevant
      // alert once and remember every crossed threshold to avoid a burst.
      final threshold = overLimitExpense ? 101 : unseen.last;
      if (delivered && store.settings['groupBudgetAlerts'] != false) {
        for (final crossed in unseen) {
          await store.put('alerts', '${p.key}:$crossed', {
            'threshold': crossed,
          }, queue: false);
        }
        continue;
      }
      {
        final recent = List<int>.from(
          store.settings['recentMessages'] as List? ?? [],
        );
        final choices = List.generate(
          15,
          (i) => i,
        ).where((i) => !recent.contains(i)).toList();
        final variants = choices[Random().nextInt(choices.length)];
        final copy = RomanNotifications.compose(
          overLimitExpense
              ? 'expense_over_limit'
              : p.key.contains('category')
              ? switch (p.key.split(':')[1]) {
                  'food' => 'food',
                  'tea' => 'snack',
                  'shopping' => 'shopping',
                  'transport' => 'transport',
                  _ => 'category_alert',
                }
              : p.key.startsWith('day:')
              ? (threshold > 100 ? 'daily_exceeded' : 'daily_approaching')
              : (threshold > 100 ? 'monthly_exceeded' : 'monthly_approaching'),
          store.settings,
          values: {
            'amount': expense?.amount ?? spent,
            'spentAmount': spent,
            'budgetAmount': limit,
            'remainingAmount': (limit - spent).clamp(0, 1 << 53),
            'exceededAmount': (spent - limit).clamp(0, 1 << 53),
            'percentage': limit > 0 ? (spent * 100 ~/ limit) : 100,
            'category': p.key.contains('category')
                ? store.categories[p.key.split(':')[1]] ?? 'category'
                : 'budget',
          },
          recent: List<String>.from(
            store.settings['notificationRecentIds'] as List? ?? [],
          ),
        );
        if (copy.body.isEmpty) continue;
        await show(
          store,
          Random().nextInt(1 << 30),
          p.key.startsWith('day:')
              ? 'Daily budget · ${threshold > 100 ? 'limit crossed' : '$threshold% reached'}'
              : 'Budget · ${threshold > 100 ? 'limit crossed' : '$threshold% reached'}',
          copy.body,
          payload: 'home',
        );
        delivered = true;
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
          'notificationRecentIds': [
            ...List<String>.from(
              store.settings['notificationRecentIds'] as List? ?? [],
            ),
            copy.id,
          ].reversed.take(30).toList().reversed.toList(),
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
      final copy = RomanNotifications.compose(
        period.value.$2 == 1
            ? 'daily_summary'
            : period.value.$2 == 2
            ? 'weekly_summary'
            : 'wrapped',
        store.settings,
        values: {'spentAmount': spent},
      );
      await show(
        store,
        period.value.$2,
        copy.title,
        copy.body,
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
        store.settings['personality'] == 'Silent mode' ||
        store.settings['silentMode'] == true) {
      return;
    }
    if (body.trim().isEmpty) return;
    wallTime = RomanNotifications.permittedTime(store.settings, wallTime);
    title = RomanNotifications.safe(title, fallback: 'My Expense Tracker');
    body = RomanNotifications.safe(
      body,
      fallback: 'Open My Expense Tracker to review your reminder.',
      emojis: store.settings['notificationEmojis'] == true,
    );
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
      notificationDetails: details(
        hidden: hidden,
        body: body,
        channel: payload == 'reports'
            ? 'reports'
            : payload == 'wishlist'
            ? 'wishlist'
            : payload == 'smart-budget'
            ? 'insights'
            : 'payments',
      ),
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
    await RomanNotifications.load();
    final dailyCopy = RomanNotifications.compose(
      'daily_review',
      store.settings,
    );
    final weeklyCopy = RomanNotifications.compose(
      'weekly_review',
      store.settings,
    );
    final monthlyCopy = RomanNotifications.compose('wrapped', store.settings);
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
        dailyCopy.title,
        dailyCopy.body,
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
        weeklyCopy.title,
        weeklyCopy.body,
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
        monthlyCopy.title,
        monthlyCopy.body,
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
            dueDate: date,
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
        var due = DateTime(
          now.year,
          now.month,
          now.day,
          18,
        ).add(Duration(days: now.hour >= 18 ? 1 : 0));
        final dueDates =
            store
                .list('splits')
                .where(
                  (r) =>
                      r['deleted'] != true &&
                      r['dueDate'] != null &&
                      FinanceActions(store).outstanding(r, pair.key) != 0,
                )
                .map((r) => DateTime.tryParse('${r['dueDate']}'))
                .whereType<DateTime>()
                .toList()
              ..sort();
        if (dueDates.isNotEmpty) {
          final date = dueDates.first;
          due = DateTime(date.year, date.month, date.day, 9);
          if (!due.isAfter(now)) {
            due = DateTime(now.year, now.month, now.day + 1, 9);
          }
        }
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
    for (final goal
        in store
            .list('goals')
            .where(
              (g) =>
                  g['deleted'] != true &&
                  g['reminder'] == true &&
                  (g['status'] ?? 'active') == 'active',
            )) {
      final remaining = (goal['target'] as int) - (goal['saved'] as int? ?? 0);
      if (remaining <= 0) continue;
      final copy = RomanNotifications.compose(
        'goal_reminder',
        store.settings,
        values: {'goalName': goal['name'], 'remainingAmount': remaining},
      );
      await schedule(
        store,
        600000 + ('${goal['id']}'.hashCode.abs() % 100000),
        copy.title,
        copy.body,
        DateTime(now.year, now.month, now.day + 1, 9),
        repeat: DateTimeComponents.dayOfWeekAndTime,
        payload: 'tools',
      );
    }
    for (final refund
        in store
            .list('refundPlans')
            .where((r) => r['deleted'] != true && r['status'] == 'pending')) {
      final due = DateTime.tryParse('${refund['dueDate']}');
      if (due == null) continue;
      var reminder = DateTime(due.year, due.month, due.day, 9);
      if (!reminder.isAfter(now)) {
        reminder = DateTime(now.year, now.month, now.day + 1, 9);
      }
      final copy = RomanNotifications.compose(
        'pending_refund',
        store.settings,
        values: {'amount': refund['amount']},
      );
      await schedule(
        store,
        700000 + ('${refund['id']}'.hashCode.abs() % 100000),
        copy.title,
        copy.body,
        reminder,
        payload: 'reports',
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
  DateTime? dueDate,
}) {
  final event = switch (kind) {
    'subscription' => 'subscription',
    'emi' => 'emi',
    'cooldown' => 'cooldown',
    'settlement' => 'settlement',
    _ => 'smart_budget',
  };
  return RomanNotifications.compose(
    event,
    store.settings,
    values: {
      'amount': amount,
      'remainingDays': days,
      'subscriptionName': name,
      'merchant': name,
      'contactName': name,
      'dueDate': dayKey(dueDate ?? indiaNow().add(Duration(days: days))),
    },
  ).body;
}
