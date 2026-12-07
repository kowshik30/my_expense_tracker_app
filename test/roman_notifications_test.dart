import 'dart:math';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/notifications/roman_notifications.dart';
import 'package:my_expense_tracker/core/localization/strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => RomanNotifications.load());
  test(
    'contextual emojis are friendly, valid, optional and enabled by default',
    () {
      for (final event in [
        'expense_over_limit',
        'detection',
        'subscription',
        'food',
        'shopping',
        'refund',
      ]) {
        final decorated = RomanNotifications.messageBody(
          'A gentle reminder.',
          event,
          {},
        );
        expect(decorated, isNot('A gentle reminder.'));
        expect(RomanNotifications.valid(decorated), true);
        expect(RomanNotifications.valid(decorated, emojis: false), false);
        expect(
          RomanNotifications.messageBody('A gentle reminder.', event, {
            'notificationEmojis': false,
          }),
          'A gentle reminder.',
        );
        expect(
          RomanNotifications.safe(decorated, emojis: false),
          'A gentle reminder.',
        );
      }
    },
  );
  test('catalog contains at least 200 unique enabled messages in each Roman language', () {
    final ids = <String>{};
    for (final l in notificationLanguages.keys.where((l) => l != 'mix')) {
      final rows = RomanNotifications.templates
          .where((t) => t['language'] == l)
          .toList();
      expect(rows.length, greaterThanOrEqualTo(200));
      final bodies = <String>{};
      for (final t in rows) {
        expect(ids.add(t['id'] as String), isTrue);
        expect(bodies.add(t['message'] as String), isTrue);
        expect(RomanNotifications.valid(t['title'] as String), isTrue);
        expect(RomanNotifications.valid(t['message'] as String), isTrue);
        expect(notificationPersonalities, contains(t['personality']));
        if (l != 'en') {
          expect(t['reviewStatus'], 'native_speaker_review_required');
        }
      }
    }
  });
  test('every template renders without unresolved placeholders or regional scripts', () {
    final data = <String, Object?>{
      'amount': 12345,
      'spentAmount': 12345,
      'budgetAmount': 20000,
      'remainingAmount': 7655,
      'exceededAmount': 100,
      'merchant': 'தமிழ் கடை',
      'category': 'हिन्दी',
      'remainingDays': 15,
      'percentage': 75,
      'subscriptionName': 'పేరు',
      'contactName': 'ಕನ್ನಡ',
      'goalName': 'தமிழ்',
      'savedAmount': 50000,
      'dueDate': '2026-12-25',
      'streakDays': 7,
      'projectedAmount': 500000,
    };
    for (final l in notificationLanguages.keys.where((l) => l != 'mix')) {
      for (final tone in notificationPersonalities) {
        for (final event
            in RomanNotifications.templates
                .map((t) => t['event'] as String)
                .toSet()) {
          final copy = RomanNotifications.compose(
            event,
            {
              'notificationLanguage': l,
              'notificationPersonality': tone,
              'notificationEmojis': false,
            },
            values: data,
            random: Random(4),
          );
          expect(copy.id, isNot(startsWith('fallback.')));
          expect(copy.language, l);
          expect(copy.body, isNot(contains('{')));
          expect(RomanNotifications.valid(copy.body, emojis: false), isTrue);
          expect(RomanNotifications.valid(copy.title), isTrue);
        }
      }
    }
  });
  test('missing data falls back safely; mix respects selected languages', () {
    final missing = RomanNotifications.compose('subscription', {
      'notificationLanguage': 'kn_latn',
    });
    expect(missing.language, 'en');
    expect(missing.body, isNot(contains('{')));
    for (var i = 0; i < 30; i++) {
      final copy = RomanNotifications.compose(
        'detection',
        {
          'notificationLanguage': 'mix',
          'notificationMix': ['kn_latn', 'hi_latn'],
          'notificationPersonality': 'Professional',
        },
        values: {'amount': 1000},
        random: Random(i),
      );
      expect(['kn_latn', 'hi_latn'], contains(copy.language));
    }
  });
  test('each language rotates 50 complete funny dialogues across budget events and restarts', () {
    for (final language in notificationLanguages.keys.where(
      (l) => l != 'mix',
    )) {
      final pool = RomanNotifications.templates
          .where(
            (t) => t['language'] == language && t['event'] == 'budget_dialogue',
          )
          .toList();
      expect(pool.length, 50);
      expect(pool.map((t) => t['message']).toSet().length, 50);
      var settings = <String, dynamic>{
        'notificationLanguage': language,
        'notificationPersonality': 'Professional',
        'notificationEmojis': true,
      };
      final used = <String>[];
      for (var i = 0; i < 125; i++) {
        final copy = RomanNotifications.compose(
          [
            'daily_approaching',
            'daily_exceeded',
            'expense_over_limit',
            'monthly_exceeded',
            'food',
          ][i % 5],
          settings,
          random: Random(i),
        );
        expect(copy.language, language);
        expect(copy.title, 'My Expense Tracker');
        expect(
          pool.map(
            (t) => RomanNotifications.messageBody(
              t['message'] as String,
              [
                'daily_approaching',
                'daily_exceeded',
                'expense_over_limit',
                'monthly_exceeded',
                'food',
              ][i % 5],
              settings,
            ),
          ),
          contains(copy.body),
        );
        expect(used.reversed.take(49), isNot(contains(copy.id)));
        used.add(copy.id);
        settings['budgetDialogueRecentIds'] =
            RomanNotifications.rememberBudgetDialogue(settings, copy);
        // Persistence through a fresh decoded settings object, with no in-memory cache.
        settings = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(settings)) as Map,
        );
      }
      expect(used.take(50).toSet().length, 50);
    }
  });
  test('Random Mix uses each selected language own dialogue pool', () {
    for (var i = 0; i < 50; i++) {
      final copy = RomanNotifications.compose('expense_over_limit', {
        'notificationLanguage': 'mix',
        'notificationMix': ['ta_latn', 'hi_latn'],
      }, random: Random(i));
      expect(['ta_latn', 'hi_latn'], contains(copy.language));
      final authored = RomanNotifications.templates.singleWhere(
        (t) => t['id'] == copy.id,
      );
      expect(authored['language'], copy.language);
      expect(
        copy.body,
        RomanNotifications.messageBody(
          authored['message'] as String,
          'expense_over_limit',
          {},
        ),
      );
    }
  });
  test('quiet hours handle overnight and urgent exceptions', () {
    final settings = {
      'quietHoursEnabled': true,
      'quietStart': 22,
      'quietEnd': 7,
      'urgentDuringQuietHours': false,
    };
    expect(
      RomanNotifications.quiet(settings, DateTime(2026, 12, 6, 23)),
      isTrue,
    );
    expect(
      RomanNotifications.permittedTime(settings, DateTime(2026, 12, 6, 23)),
      DateTime(2026, 12, 7, 7),
    );
    expect(
      RomanNotifications.quiet(
        {...settings, 'urgentDuringQuietHours': true},
        DateTime(2026, 12, 6, 23),
        urgent: true,
      ),
      isFalse,
    );
  });
  testWidgets('notification language scope cannot translate the English UI', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LanguageScope(
          language: 'Tamil',
          child: Scaffold(body: AppText('Today')),
        ),
      ),
    );
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('இன்று'), findsNothing);
  });
}
