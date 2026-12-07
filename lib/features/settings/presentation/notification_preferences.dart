import 'package:flutter/material.dart';

import '../../../core/notifications/roman_notifications.dart';
import '../../../shared/widgets/common.dart';
import '../../planning/presentation/planning.dart';
import 'settings.dart';

class NotificationPreferencesPage extends StatefulWidget {
  const NotificationPreferencesPage({super.key});
  @override
  State<NotificationPreferencesPage> createState() =>
      _NotificationPreferencesPageState();
}

class _NotificationPreferencesPageState
    extends State<NotificationPreferencesPage> {
  @override
  void initState() {
    super.initState();
    RomanNotifications.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = LedgerScope.of(context),
        store = LedgerScope.of(context).store,
        s = LedgerScope.of(context).store.settings;
    Future<void> change(String key, Object value) async {
      await store.updateSettings({
        key: value,
        if (key == 'silentMode' && value == false) 'personality': 'Friendly',
      });
      await scope.notifications.refreshReminders(store);
    }

    Widget toggle(String key, String label, {bool initial = false}) =>
        SwitchListTile(
          title: Text(label),
          value: s[key] as bool? ?? initial,
          onChanged: (v) => perform(context, () => change(key, v)),
        );
    final language =
        notificationLanguages.containsKey(s['notificationLanguage'])
        ? s['notificationLanguage'] as String
        : 'en';
    final tone =
        notificationPersonalities.contains(s['notificationPersonality'])
        ? s['notificationPersonality'] as String
        : 'Friendly';
    final copy = RomanNotifications.compose(
      'daily_approaching',
      s,
      values: {
        'percentage': 75,
        'remainingAmount': 25000,
        'spentAmount': 75000,
        'budgetAmount': 100000,
      },
    );
    return PageBody(
      title: 'Notifications',
      children: [
        ListTile(
          title: const Text('Permission status'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPage(context, const PermissionsPage()),
        ),
        SwitchListTile(
          title: const Text('Enable Notifications'),
          value: s['notifications'] == true,
          onChanged: (v) => perform(context, () async {
            if (v) {
              await scope.notifications.enable(store);
            } else {
              await change('notifications', false);
            }
          }),
        ),
        DropdownButtonFormField<String>(
          initialValue: language,
          decoration: const InputDecoration(labelText: 'Notification Language'),
          items: [
            for (final l in notificationLanguages.entries)
              DropdownMenuItem(value: l.key, child: Text(l.value)),
          ],
          onChanged: (v) =>
              perform(context, () => change('notificationLanguage', v!)),
        ),
        if (language == 'mix') ...[
          const Text('Languages in Random Mix'),
          for (final l in notificationLanguages.entries.where(
            (l) => l.key != 'mix',
          ))
            CheckboxListTile(
              title: Text(l.value),
              value: List<String>.from(
                s['notificationMix'] as List? ??
                    ['en', 'ta_latn', 'kn_latn', 'hi_latn', 'te_latn'],
              ).contains(l.key),
              onChanged: (v) => perform(context, () async {
                final set = List<String>.from(
                  s['notificationMix'] as List? ??
                      ['en', 'ta_latn', 'kn_latn', 'hi_latn', 'te_latn'],
                ).toSet();
                if (v == true) {
                  set.add(l.key);
                } else {
                  set.remove(l.key);
                }
                await change('notificationMix', set.toList());
              }),
            ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: tone,
          decoration: const InputDecoration(
            labelText: 'Notification Personality',
          ),
          items: [
            for (final t in notificationPersonalities)
              DropdownMenuItem(value: t, child: Text(t)),
          ],
          onChanged: (v) =>
              perform(context, () => change('notificationPersonality', v!)),
        ),
        toggle('silentMode', 'Silent Mode'),
        toggle('notificationEmojis', 'Enable Emojis', initial: true),
        const ListTile(
          title: Text('Application language remains English'),
          subtitle: Text(
            'Notification titles and messages use Roman script. Action buttons remain English.',
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: Text(copy.title),
            subtitle: Text(copy.body),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => perform(context, () async {
                await store.updateSettings({
                  'budgetDialogueRecentIds':
                      RomanNotifications.rememberBudgetDialogue(s, copy),
                });
                if (mounted) setState(() {});
              }),
              child: const Text('Preview Notification'),
            ),
            FilledButton(
              onPressed: () => perform(context, () async {
                await scope.notifications.show(
                  store,
                  9021,
                  copy.title,
                  copy.body,
                );
                await store.updateSettings({
                  'budgetDialogueRecentIds':
                      RomanNotifications.rememberBudgetDialogue(
                        store.settings,
                        copy,
                      ),
                });
                if (mounted) setState(() {});
              }),
              child: const Text('Send Test Notification'),
            ),
          ],
        ),
        toggle('quietHoursEnabled', 'Quiet Hours'),
        if (s['quietHoursEnabled'] == true)
          ListTile(
            title: const Text('Quiet hours in Asia/Kolkata'),
            subtitle: Text(
              '${s['quietStart'] ?? 22}:00 to ${s['quietEnd'] ?? 7}:00',
            ),
            onTap: () => perform(context, () async {
              final r = await fieldsDialog(
                context,
                'Quiet Hours',
                {'start': 'Start hour (0–23)', 'end': 'End hour (0–23)'},
                initial: {
                  'start': '${s['quietStart'] ?? 22}',
                  'end': '${s['quietEnd'] ?? 7}',
                },
              );
              if (r == null) return;
              final start = int.tryParse(r['start']!),
                  end = int.tryParse(r['end']!);
              if (start == null ||
                  end == null ||
                  start < 0 ||
                  start > 23 ||
                  end < 0 ||
                  end > 23) {
                throw const FormatException('Use hours from 0 to 23');
              }
              await store.updateSettings({
                'quietStart': start,
                'quietEnd': end,
              });
              await scope.notifications.refreshReminders(store);
            }),
          ),
        toggle(
          'urgentDuringQuietHours',
          'Allow urgent budget and approval alerts during Quiet Hours',
          initial: true,
        ),
        toggle(
          'repeatedOverspending',
          'Repeated Overspending Alerts',
          initial: true,
        ),
        const Text(
          'When enabled, every newly confirmed expense above the daily limit can trigger another alert.',
        ),
        toggle(
          'groupBudgetAlerts',
          'Group simultaneous budget threshold alerts',
          initial: true,
        ),
        ListTile(
          title: const Text('Notification Frequency'),
          subtitle: Text(
            'Other alerts: minimum ${s['notificationCooldownMinutes'] ?? 0} minutes apart; repeated overspending and approvals are separate.',
          ),
          onTap: () => perform(context, () async {
            final r = await fieldsDialog(
              context,
              'Notification cooldown',
              {'minutes': 'Minutes (0–1440)'},
              initial: {'minutes': '${s['notificationCooldownMinutes'] ?? 0}'},
            );
            if (r == null) return;
            final n = int.tryParse(r['minutes']!);
            if (n == null || n < 0 || n > 1440) {
              throw const FormatException('Use 0 to 1440 minutes');
            }
            await change('notificationCooldownMinutes', n);
          }),
        ),
        ListTile(
          title: const Text('Budget Alert Thresholds'),
          subtitle: Text(store.budgets.thresholds.join(', ')),
          onTap: () => openPage(context, const DetailedBudgetsPage()),
        ),
        toggle(
          'hideSensitive',
          'Notification Privacy: hide details on lock screen',
          initial: true,
        ),
        toggle('dailyBudgetAlerts', 'Daily budget alerts', initial: true),
        toggle(
          'monthlyBudgetAlerts',
          'Monthly and category budget alerts',
          initial: true,
        ),
        toggle(
          'subscriptionReminders',
          'Subscription reminders',
          initial: true,
        ),
        toggle('emiReminders', 'EMI reminders', initial: true),
        toggle(
          'cooldownReminders',
          'Purchase cooldown reminders',
          initial: true,
        ),
        toggle('settlementReminders', 'Settlement reminders'),
        toggle('smartBudgetRecommendations', 'Smart budget recommendations'),
        toggle('dailySummary', 'Daily expense summary', initial: true),
        toggle('weeklySummary', 'Weekly expense summary', initial: true),
        toggle(
          'monthlySummary',
          'Monthly Expense Wrapped reminder',
          initial: true,
        ),
        ExpansionTile(
          title: const Text('Quick approval categories'),
          children: [
            for (var index = 0; index < 5; index++)
              Builder(
                builder: (context) {
                  final categories = List<String>.from(
                    s['quickApprovalCategories'] as List? ??
                        ['food', 'tea', 'groceries', 'investments', 'other'],
                  );
                  return DropdownButtonFormField<String>(
                    initialValue: categories[index],
                    decoration: InputDecoration(
                      labelText: 'Category ${index + 1}',
                    ),
                    items: [
                      for (final c in store.categories.entries)
                        DropdownMenuItem(value: c.key, child: Text(c.value)),
                    ],
                    onChanged: (v) => perform(context, () async {
                      categories[index] = v!;
                      await change('quickApprovalCategories', categories);
                    }),
                  );
                },
              ),
          ],
        ),
        ExpansionTile(
          title: const Text('Individual event toggles'),
          children: [
            for (final event
                in RomanNotifications.templates
                    .map((t) => t['event'] as String)
                    .toSet())
              SwitchListTile(
                title: Text(event.replaceAll('_', ' ')),
                value: (s['notificationEventToggles'] as Map?)?[event] != false,
                onChanged: (v) => perform(
                  context,
                  () => change('notificationEventToggles', {
                    ...?(s['notificationEventToggles'] as Map?),
                    event: v,
                  }),
                ),
              ),
          ],
        ),
        toggle(
          'backupPreferences',
          'Back up notification preferences to my private Sheet',
        ),
        const Text(
          'Tamil, Kannada, Hindi and Telugu drafts are in Roman script. Native-speaker review is still required; language settings never change the English interface.',
        ),
      ],
    );
  }
}
