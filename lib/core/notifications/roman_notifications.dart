import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../../shared/models/models.dart';

const notificationLanguages = <String, String>{
  'en': 'English',
  'ta_latn': 'Tamil (Tanglish)',
  'kn_latn': 'Kannada (Kanglish)',
  'hi_latn': 'Hindi (Hinglish)',
  'te_latn': 'Telugu (Romanized Telugu)',
  'mix': 'Random Mix',
};
const notificationPersonalities = [
  'Friendly',
  'Funny',
  'Savage',
  'Motivational',
  'Professional',
];

class NotificationCopy {
  const NotificationCopy(this.id, this.language, this.title, this.body);
  final String id, language, title, body;
}

class RomanNotifications {
  // Complete, independently stored copy shared across spending events so a
  // threshold change cannot repeat the same joke under a different event ID.
  static const budgetDialogueEvents = {
    'budget_dialogue',
    'daily_approaching',
    'daily_exceeded',
    'expense_over_limit',
    'monthly_approaching',
    'monthly_exceeded',
    'category_alert',
    'food',
    'snack',
    'shopping',
    'transport',
  };
  static final templates = <Map<String, dynamic>>[];
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= _load().catchError((Object e) {
    _loading = null;
    throw e;
  });
  static Future<void> _load() async {
    final loaded = <Map<String, dynamic>>[];
    for (final language in notificationLanguages.keys.where(
      (l) => l != 'mix',
    )) {
      final data = jsonDecode(
        await rootBundle.loadString('assets/notifications/$language.json'),
      ) as Map;
      loaded.addAll(
        (data['templates'] as List).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
    }
    templates
      ..clear()
      ..addAll(loaded);
  }

  static const moneyKeys = {
    'amount',
    'spentAmount',
    'budgetAmount',
    'remainingAmount',
    'exceededAmount',
    'savedAmount',
    'projectedAmount',
  };
  static const allowedEmojis = {
    '🎉',
    '💡',
    '✅',
    '🙂',
    '📊',
    '🌿',
    '💜',
    '🛒',
    '🧾',
    '💰',
    '🔔',
    '🌱',
    '🍲',
    '🍵',
    '🚗',
  };
  static final _emojiRunes = {
    for (final emoji in allowedEmojis) emoji.runes.single,
  };
  static bool emojisEnabled(Map<String, dynamic> settings) =>
      settings['notificationEmojis'] != false;
  static String messageBody(
    String message,
    String event,
    Map<String, dynamic> settings, {
    String? emoji,
  }) {
    if (!emojisEnabled(settings)) return message;
    final contextual = switch (event) {
      'daily_approaching' ||
      'expense_over_limit' ||
      'cooldown' ||
      'wishlist' => '🌿',
      'daily_exceeded' || 'monthly_exceeded' || 'budget_dialogue' => '💜',
      'food' => '🍲',
      'snack' => '🍵',
      'shopping' => '🛒',
      'transport' => '🚗',
      'detection' => '🧾',
      'income' || 'salary' => '💰',
      'refund' => '✅',
      'goal_reminder' || 'savings_goal' => '🌱',
      'subscription' ||
      'emi' ||
      'settlement' ||
      'pending_refund' ||
      'borrowed' ||
      'lent' => '🔔',
      'wrapped' ||
      'daily_review' ||
      'weekly_review' ||
      'monthly_approaching' => '📊',
      _ => '🙂',
    };
    final selected = emoji != null && allowedEmojis.contains(emoji)
        ? emoji
        : contextual;
    return '$message $selected';
  }

  static bool valid(String text, {bool emojis = true}) => text.runes.every(
    (r) =>
        r >= 32 && r <= 126 ||
        r >= 0xc0 && r <= 0x24f ||
        [0x20b9, 0x20ac, 0xa3].contains(r) ||
        emojis && _emojiRunes.contains(r),
  );
  static String safe(
    String value, {
    String fallback = 'Transaction',
    bool emojis = false,
  }) {
    var text = value
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
        .replaceAll('’', "'")
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('·', '-')
        .replaceAll('…', '...')
        .trim();
    if (!emojis) {
      for (final e in allowedEmojis) {
        text = text.replaceAll(e, '');
      }
    }
    if (!valid(text, emojis: emojis)) return fallback;
    text = text.trim();
    return text.isEmpty ? fallback : text.substring(0, min(text.length, 300));
  }

  static NotificationCopy compose(
    String event,
    Map<String, dynamic> settings, {
    Map<String, Object?> values = const {},
    Iterable<String> recent = const [],
    Random? random,
  }) {
    final rng = random ?? Random();
    if ((settings['notificationEventToggles'] as Map?)?[event] == false) {
      return const NotificationCopy('disabled', 'en', '', '');
    }
    var language = settings['notificationLanguage'] as String? ?? 'en';
    if (language == 'mix') {
      final choices =
          List<String>.from(
                settings['notificationMix'] as List? ??
                    ['en', 'ta_latn', 'kn_latn', 'hi_latn', 'te_latn'],
              )
              .where((l) => notificationLanguages.containsKey(l) && l != 'mix')
              .toList();
      language = choices.isEmpty ? 'en' : choices[rng.nextInt(choices.length)];
    }
    if (budgetDialogueEvents.contains(event)) {
      var pool = templates
          .where(
            (t) =>
                t['event'] == 'budget_dialogue' &&
                t['language'] == language &&
                t['enabled'] == true,
          )
          .toList();
      if (pool.isEmpty) {
        language = 'en';
        pool = templates
            .where(
              (t) =>
                  t['event'] == 'budget_dialogue' &&
                  t['language'] == language &&
                  t['enabled'] == true,
            )
            .toList();
      }
      if (pool.isNotEmpty) {
        final saved =
            (settings['budgetDialogueRecentIds'] as Map?)?[language] as List? ??
            [];
        final ids = pool.map((t) => t['id']).toSet();
        final history = [
          ...saved,
          ...recent,
        ].where((id) => ids.contains(id)).toList();
        // Keep one choice available even after the entire pool has been used.
        // A 50-line pool therefore never repeats within the last 49 alerts.
        final excluded = history.reversed.toSet().take(pool.length - 1).toSet();
        final fresh = pool.where((t) => !excluded.contains(t['id'])).toList();
        final chosen = fresh[rng.nextInt(fresh.length)];
        return NotificationCopy(
          chosen['id'] as String,
          language,
          'My Expense Tracker',
          messageBody(chosen['message'] as String, event, settings),
        );
      }
    }
    final personality =
        settings['notificationPersonality'] as String? ?? 'Friendly';
    final filled = <String, String>{};
    for (final item in values.entries) {
      if (item.value == null) continue;
      filled[item.key] = moneyKeys.contains(item.key) && item.value is int
          ? 'Rs. ${moneyInput(item.value as int)}'
          : safe(
              '${item.value}',
              fallback: switch (item.key) {
                'merchant' => 'the merchant',
                'contactName' => 'your contact',
                'category' => 'this category',
                'subscriptionName' => 'your payment',
                'goalName' => 'your goal',
                _ => 'recorded value',
              },
            );
    }
    for (final key in [
      'merchant',
      'contactName',
      'category',
      'subscriptionName',
      'goalName',
    ]) {
      filled.putIfAbsent(
        key,
        () => switch (key) {
          'merchant' => 'the merchant',
          'contactName' => 'your contact',
          'category' => 'this category',
          'subscriptionName' => 'your payment',
          _ => 'your goal',
        },
      );
    }
    bool eligible(Map<String, dynamic> t, String lang) =>
        t['enabled'] == true &&
        t['language'] == lang &&
        t['event'] == event &&
        t['personality'] == personality &&
        (t['placeholders'] as List).every((p) => filled.containsKey(p));
    var choices = templates.where((t) => eligible(t, language)).toList();
    if (choices.isEmpty) {
      language = 'en';
      choices = templates.where((t) => eligible(t, 'en')).toList();
    }
    final fresh = choices.where((t) => !recent.contains(t['id'])).toList();
    if (fresh.isNotEmpty) {
      choices = fresh;
    } else if (recent.isNotEmpty && choices.length > 1) {
      choices = choices.where((t) => t['id'] != recent.last).toList();
    }
    if (choices.isEmpty) {
      return NotificationCopy(
        'fallback.$event',
        'en',
        'My Expense Tracker',
        'Open My Expense Tracker to review ${safe(event.replaceAll('_', ' '))}.',
      );
    }
    final t = choices[rng.nextInt(choices.length)];
    var body = (t['message'] as String).replaceAllMapped(
      RegExp(r'\{([A-Za-z]+)\}'),
      (m) => filled[m[1]]!,
    );
    body = messageBody(body, event, settings, emoji: t['emoji'] as String?);
    if (body.contains('{') || !valid(body, emojis: emojisEnabled(settings))) {
      return NotificationCopy(
        'fallback.$event',
        'en',
        'My Expense Tracker',
        'Open My Expense Tracker to review your recorded finances.',
      );
    }
    return NotificationCopy(
      t['id'] as String,
      language,
      t['title'] as String,
      body,
    );
  }

  static Map<String, dynamic> rememberBudgetDialogue(
    Map<String, dynamic> settings,
    NotificationCopy copy,
  ) {
    final history = Map<String, dynamic>.from(
      settings['budgetDialogueRecentIds'] as Map? ?? {},
    );
    if (copy.id.contains('.budget_dialogue.')) {
      history[copy.language] = [
        ...List<String>.from(history[copy.language] as List? ?? []),
        copy.id,
      ].reversed.take(49).toList().reversed.toList();
    }
    return history;
  }

  static bool quiet(
    Map<String, dynamic> settings,
    DateTime at, {
    bool urgent = false,
  }) {
    if (settings['quietHoursEnabled'] != true ||
        urgent && settings['urgentDuringQuietHours'] != false) {
      return false;
    }
    final start = settings['quietStart'] as int? ?? 22,
        end = settings['quietEnd'] as int? ?? 7;
    return start == end ||
        (start < end
            ? at.hour >= start && at.hour < end
            : at.hour >= start || at.hour < end);
  }

  static DateTime permittedTime(
    Map<String, dynamic> settings,
    DateTime at, {
    bool urgent = false,
  }) {
    if (!quiet(settings, at, urgent: urgent)) return at;
    final end = settings['quietEnd'] as int? ?? 7;
    var next = DateTime(at.year, at.month, at.day, end);
    if (!next.isAfter(at)) next = next.add(const Duration(days: 1));
    return next;
  }
}
