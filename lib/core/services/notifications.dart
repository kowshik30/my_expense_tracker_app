import 'dart:math';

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
    const suffix = [
      'Review the next purchase.',
      'Essentials first.',
      'A short pause can help.',
    ];
    const tanglishSuffix = [
      'Adutha selavu konjam yosichu pannu nanba.',
      'Thevaiyana selavu mattum pannalaam.',
      'Wallet-ku konjam rest kudu!',
    ];
    final endings =
        language == 'Tanglish' &&
            personality != 'Professional' &&
            personality != 'English'
        ? tanglishSuffix
        : suffix;
    return '$category: ${personality == 'Savage Tamil' ? 'Wallet-ku vacation approve pannalaama? ' : ''}$line ${endings[variant % endings.length]}\nSpent ${Money.formatPaise(spent)} · Limit ${Money.formatPaise(limit)} · Remaining ${Money.formatPaise(limit - spent)}';
  }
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
                  'Approve',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  'edit',
                  'Edit & Log',
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(
                  'reject',
                  'Discard',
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
                'log',
                'Approve',
                showsUserInterface: true,
              ),
              AndroidNotificationAction(
                'reject',
                'Discard',
                showsUserInterface: true,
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

  Future<void> checkBudgets(LedgerStore store, {DateTime? at}) async {
    if (!ready ||
        store.settings['notifications'] != true ||
        store.settings['personality'] == 'Silent mode') {
      return;
    }
    if (!await permissionGranted()) return;
    final stats = store.stats(at);
    final now = stats.now;
    final periods = <String, (int, int)>{
      'day:${dayKey(now)}': (stats.todaySpent, store.budgets.dayLimit(now)),
      'month:${monthKey(now)}': (
        stats.monthlySpent,
        store.budgets.monthLimit(now),
      ),
      for (final c in store.budgets.categories.entries)
        'category:${c.key}:${monthKey(now)}': (
          stats.categories(stats.month)[c.key] ?? 0,
          c.value,
        ),
    };
    for (final p in periods.entries) {
      final (spent, limit) = p.value;
      if (limit <= 0) continue;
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
      if (unseen.isEmpty) continue;
      // A large payment can cross several thresholds: send the most relevant
      // alert once and remember every crossed threshold to avoid a burst.
      final threshold = unseen.last;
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
        );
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

  Future<void> refreshReminders(LedgerStore store) async {
    if (!ready) return;
    await plugin.cancelAllPendingNotifications();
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
        in store.list('recurring').where((r) => r['status'] == 'active')) {
      final date = DateTime.tryParse(r['next'] as String? ?? '');
      if (date != null) {
        await schedule(
          store,
          100 + (r['id'] as String).hashCode.abs() % 100000,
          'Upcoming renewal',
          '${r['name']}: ${Money.formatPaise(r['amount'] as int)}. Confirm only after payment.',
          date.subtract(const Duration(days: 1)),
          payload: 'subscriptions',
        );
      }
    }
    for (final r
        in store.list('cooldowns').where((r) => r['status'] == 'waiting')) {
      await schedule(
        store,
        200000 + (r['id'] as String).hashCode.abs() % 100000,
        'Purchase cooldown complete',
        'Review ${r['name']} before deciding to buy.',
        DateTime.parse(r['due'] as String),
        payload: 'tools',
      );
    }
  }
}
