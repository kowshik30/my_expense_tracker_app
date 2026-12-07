import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_tracker/core/notifications/roman_notifications.dart';
import 'package:my_expense_tracker/core/localization/strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => RomanNotifications.load());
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
            {'notificationLanguage': l, 'notificationPersonality': tone},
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
    final missing = RomanNotifications.compose('daily_exceeded', {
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
