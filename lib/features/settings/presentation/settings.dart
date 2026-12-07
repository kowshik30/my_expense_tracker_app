import '../../../core/localization/strings.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/notifications/sms_parser.dart';
import '../../../core/security/security.dart';
import '../../../core/services/background.dart';
import '../../../core/services/sms_service.dart';
import '../../../shared/widgets/common.dart';
import '../../planning/presentation/planning.dart';
import '../../planning/presentation/financial_pages.dart';
import 'notification_preferences.dart';
import 'appearance_section.dart';
import '../../reports/presentation/reports.dart';
import '../../transactions/presentation/transactions.dart';
import '../../dashboard/presentation/analytics_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.notificationsOnly = false});
  final bool notificationsOnly;
  @override
  Widget build(BuildContext context) {
    if (notificationsOnly) return const NotificationPreferencesPage();
    final scope = LedgerScope.of(context);
    final store = scope.store;
    final s = store.settings;
    Widget toggle(String key, String title, {bool defaultValue = false}) =>
        SwitchListTile(
          title: AppText(title),
          value: s[key] as bool? ?? defaultValue,
          onChanged: (v) => perform(context, () async {
            if (key == 'notifications' &&
                v &&
                !await scope.notifications.requestPermission()) {
              throw StateError(
                'Notification permission denied. Manual tracking remains available.',
              );
            }
            await store.updateSettings({key: v});
            await scope.notifications.refreshReminders(store);
          }),
        );
    Widget choice(
      String key,
      String title,
      List<String> values,
      String fallback,
    ) => ListTile(
      title: AppText(title),
      trailing: DropdownButton<String>(
        value: s[key] as String? ?? fallback,
        items: [
          for (final v in values) DropdownMenuItem(value: v, child: AppText(v)),
        ],
        onChanged: (v) =>
            perform(context, () => store.updateSettings({key: v})),
      ),
    );
    return PageBody(
      title: notificationsOnly ? 'Notification settings' : 'Settings',
      children: [
        if (!notificationsOnly) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'PREFERENCES',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.mark_chat_unread_outlined),
            title: const Text('SMS & notification setup'),
            subtitle: const Text(
              'Permissions, automatic detection & test alert',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPage(context, const PermissionsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.donut_large_outlined),
            title: const Text('Advanced analytics'),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () =>
                openPage(context, const AdvancedAnalyticsPage(analytics: true)),
          ),
          ListTile(
            leading: const Icon(Icons.insights_outlined),
            title: const Text('Spending insights'),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () => openPage(context, const InsightsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.savings_outlined),
            title: const Text('Savings goals'),
            onTap: () => openPage(context, const GoalsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.autorenew_rounded),
            title: const Text('Subscriptions'),
            onTap: () => openPage(context, const RecurringPage()),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Reports & exports'),
            onTap: () => openPage(context, const ReportsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Challenges'),
            onTap: () => openPage(context, const ChallengesPage()),
          ),
          ListTile(
            leading: const Icon(Icons.hourglass_empty_rounded),
            title: const Text('Purchase tools'),
            onTap: () => openPage(context, const ToolsPage()),
          ),
          const Divider(),
          if (s['legacyPlaintextPresent'] == true)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: AppText('Legacy prototype records retained'),
                subtitle: AppText(
                  'New ledger records are encrypted. Original prototype tables are preserved as rollback data and may contain unencrypted records. Export and verify a backup before removing the old app data.',
                ),
              ),
            ),
          SwitchListTile(
            title: const AppText('Periodic background sync and detection'),
            subtitle: const AppText(
              'Best effort, approximately hourly when the OS permits.',
            ),
            value: s['background'] == true,
            onChanged: store.demo
                ? null
                : (v) => perform(context, () async {
                    await configureBackground(v);
                    await store.updateSettings({'background': v});
                  }),
          ),
          toggle(
            'widgetDetails',
            'Show financial details on Android home widget',
          ),
          const AppearanceSection(),
          const ListTile(
            title: Text('Application language'),
            subtitle: Text(
              'English. Choose notification language independently in Notifications.',
            ),
          ),
          ListTile(
            title: const Text('Accounts and wallets'),
            leading: const Icon(Icons.account_balance_wallet_outlined),
            onTap: () => openPage(context, const AccountsPage()),
          ),
          ListTile(
            title: const Text('Quick expense templates'),
            leading: const Icon(Icons.bolt_outlined),
            onTap: () => openPage(context, const ExpenseTemplatesPage()),
          ),
          ListTile(
            title: const Text('Merchant category rules'),
            leading: const Icon(Icons.rule),
            onTap: () => openPage(context, const MerchantRulesPage()),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_sync_outlined),
            title: const AppText('Google account & Sheets sync'),
            subtitle: AppText(
              s['sheetsWebAppEnabled'] == true
                  ? 'Connected through your Sheets web app'
                  : s['googleConnected'] == true
                  ? '${s['googleEmail']}'
                  : 'Optional · works offline without Google',
            ),
            onTap: () => openPage(context, const SyncPage()),
          ),
          ListTile(
            leading: const Icon(Icons.sms_outlined),
            title: const AppText('SMS / pasted transaction detection'),
            onTap: () => openPage(context, const DetectionPage()),
          ),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const AppText('Manage categories'),
            onTap: () => openPage(context, const CategoriesPage()),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const AppText('Notification settings'),
            onTap: () =>
                openPage(context, const SettingsPage(notificationsOnly: true)),
          ),
          SwitchListTile(
            title: const AppText('Biometric lock'),
            value: s['biometric'] == true,
            onChanged: store.demo
                ? null
                : (v) => perform(context, () async {
                    if (v &&
                        !await LocalAuthentication().authenticate(
                          localizedReason: 'Confirm biometric protection',
                          biometricOnly: true,
                        )) {
                      throw StateError(
                        'Biometric verification was not completed',
                      );
                    }
                    await store.updateSettings({'biometric': v});
                  }),
          ),
          ListTile(
            leading: const Icon(Icons.pin_outlined),
            title: AppText(
              s['pinEnabled'] == true
                  ? 'Change or disable PIN lock'
                  : 'Set six-digit PIN lock',
            ),
            onTap: store.demo
                ? null
                : () => perform(context, () async {
                    final controller = TextEditingController();
                    final current = TextEditingController();
                    final value = await showDialog<String>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const AppText('PIN lock'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (s['pinEnabled'] == true)
                              TextField(
                                controller: current,
                                obscureText: true,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: tr(context, 'Current PIN'),
                                ),
                              ),
                            TextField(
                              controller: controller,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              decoration: InputDecoration(
                                labelText: tr(
                                  context,
                                  'New PIN (blank disables lock)',
                                ),
                              ),
                            ),
                          ],
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const AppText('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, controller.text),
                            child: const AppText('Save'),
                          ),
                        ],
                      ),
                    );
                    if (value == null) return;
                    if (s['pinEnabled'] == true &&
                        !await AppSecurity.verify(current.text)) {
                      throw StateError('Current PIN is incorrect');
                    }
                    if (value.isNotEmpty) await AppSecurity.setPin(value);
                    await store.updateSettings({
                      'pinEnabled': value.isNotEmpty,
                    });
                  }),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const AppText('Export encrypted-ledger data as JSON'),
            subtitle: const AppText(
              'Export contains readable financial data. Share it only where you choose.',
            ),
            onTap: () => perform(context, () async {
              await SharePlus.instance.share(
                ShareParams(
                  files: [
                    XFile.fromData(
                      utf8.encode(store.exportJson()),
                      mimeType: 'application/json',
                      name: 'selavu-backup.json',
                    ),
                  ],
                  fileNameOverrides: ['selavu-backup.json'],
                ),
              );
            }),
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const AppText('Restore JSON backup'),
            subtitle: const AppText(
              'Paste a previously exported backup. Existing IDs are updated.',
            ),
            onTap: () => perform(context, () async {
              final r = await fieldsDialog(context, 'Restore backup', {
                'json': 'Paste backup JSON',
              });
              if (r == null) return;
              if (!context.mounted ||
                  !await confirm(
                    context,
                    'Restore backup?',
                    'Matching record IDs will be updated. Export a backup first if you need current versions.',
                  )) {
                return;
              }
              await store.restoreBackup(r['json']!);
            }),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const AppText('Delete local data'),
            subtitle: const AppText(
              'Cloud data is kept. Export a backup before deleting.',
            ),
            onTap: () => perform(context, () async {
              if (await confirm(
                context,
                'Delete all local data?',
                'This permanently erases this device’s ledger, settings, receipts, and unsynchronized changes. Your Google Sheet is kept.',
              )) {
                await scope.notifications.plugin.cancelAll();
                if (Platform.isAndroid) await SmsService.disable(store);
                await configureBackground(false);
                await AppSecurity.secure.deleteAll();
                await store.clear(eraseLegacy: true);
                if (context.mounted) {
                  Navigator.popUntil(context, (r) => r.isFirst);
                }
              }
            }),
          ),
          const ListTile(
            title: AppText('Privacy'),
            subtitle: AppText(
              'Financial records and receipt payloads are encrypted on mobile with AES-GCM and a device-protected key. Raw SMS and email bodies are processed locally and discarded. No bank passwords, OTPs, CVVs, or full account/card numbers are stored. Revoking SMS access is available in Android app permissions.',
            ),
          ),
        ],
        if (notificationsOnly) ...[
          ListTile(
            leading: const Icon(Icons.verified_outlined),
            title: const Text('Permission status & test notification'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPage(context, const PermissionsPage()),
          ),
          toggle('notifications', 'Enable notifications'),
          toggle(
            'dailyBudgetAlerts',
            'Daily budget alerts',
            defaultValue: true,
          ),
          toggle(
            'monthlyBudgetAlerts',
            'Monthly & category budget alerts',
            defaultValue: true,
          ),
          toggle(
            'subscriptionReminders',
            'Subscription reminders',
            defaultValue: true,
          ),
          toggle('emiReminders', 'EMI reminders', defaultValue: true),
          toggle(
            'cooldownReminders',
            'Purchase cooldown reminders',
            defaultValue: true,
          ),
          toggle('settlementReminders', 'Settlement reminders'),
          toggle('smartBudgetRecommendations', 'Smart budget recommendations'),
          choice('personality', 'Personality', [
            'Friendly Tamil',
            'Savage Tamil',
            'Motivational',
            'Professional',
            'English',
            'Silent mode',
          ], 'Friendly Tamil'),
          toggle(
            'hideSensitive',
            'Hide notification details on lock screen',
            defaultValue: true,
          ),
          toggle(
            'dailySummary',
            'Daily report reminder at 9 PM',
            defaultValue: true,
          ),
          toggle(
            'weeklySummary',
            'Weekly report reminder on Sunday',
            defaultValue: true,
          ),
          toggle(
            'monthlySummary',
            'Monthly report & month-end review',
            defaultValue: true,
          ),
          const AppText(
            'All schedules use Asia/Kolkata. Android and iOS may delay background reminders. Notification actions open the approval screen so you can review before recording a payment.',
          ),
        ],
      ],
    );
  }
}

class DetectionPage extends StatefulWidget {
  const DetectionPage({super.key});
  @override
  State<DetectionPage> createState() => _DetectionPageState();
}

class _DetectionPageState extends State<DetectionPage> {
  final text = TextEditingController();
  int days = 7;
  bool busy = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> importSms() async {
    final scope = LedgerScope.of(context);
    if (scope.store.settings['smsEnabled'] != true) {
      await SmsService.enable(scope.store);
    }
    final count = await SmsService.scan(scope.store, days: days);
    await scope.store.updateSettings({
      'lastSmsImport': DateTime.now().toUtc().toIso8601String(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count transaction messages parsed. Review new detections in History → Pending approvals.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = LedgerScope.of(context);
    return PageBody(
      title: 'Transaction detection',
      children: [
        ListTile(
          leading: const Icon(Icons.security_outlined),
          title: const Text('Enable automatic SMS detection'),
          subtitle: const Text('Grant SMS and notification permissions'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPage(context, const PermissionsPage()),
        ),
        const AppText(
          'SMS reading is available only in explicitly enabled, eligible Android builds. iOS and standard Android builds support pasting transaction text. Nothing is confirmed automatically.',
        ),
        TextField(
          controller: text,
          maxLines: 6,
          decoration: InputDecoration(
            labelText: tr(context, 'Paste bank SMS or transaction email text'),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => perform(context, () async {
            final parsed = SmsTransactionParser(
              amountPattern: scope.store.settings['smsPattern'] as String?,
            ).parse(text.text);
            if (parsed == null) {
              throw const FormatException(
                'No completed transaction recognized. Review it manually.',
              );
            }
            await scope.store.ingest(
              parsed.toEntry(source: 'paste', sourceId: ''),
            );
            text.clear();
            if (context.mounted) openPage(context, const ApprovalsPage());
          }),
          child: const AppText('Detect and review'),
        ),
        DropdownButton<int>(
          value: days,
          items: [
            for (final d in [7, 30, 90])
              DropdownMenuItem(value: d, child: AppText('Last $d days')),
          ],
          onChanged: (v) => setState(() => days = v!),
        ),
        OutlinedButton(
          onPressed: busy
              ? null
              : () => perform(context, () async {
                  setState(() => busy = true);
                  try {
                    await importSms();
                  } finally {
                    if (mounted) setState(() => busy = false);
                  }
                }),
          child: const AppText('Import historical SMS'),
        ),
        OutlinedButton(
          onPressed: () => perform(context, () async {
            final r = await fieldsDialog(
              context,
              'SMS amount parsing rule',
              {
                'pattern':
                    'Regex with one amount capture group (blank uses default)',
              },
              initial: {
                'pattern': scope.store.settings['smsPattern'] as String? ?? '',
              },
            );
            if (r == null) return;
            final p = r['pattern']!;
            if (p.isNotEmpty) RegExp(p);
            await scope.store.updateSettings({
              'smsPattern': p.isEmpty ? null : p,
            });
          }),
          child: const AppText('Configure parsing rule'),
        ),
        OutlinedButton(
          onPressed: () =>
              perform(context, () => SmsService.disable(scope.store)),
          child: const AppText('Disable SMS detection'),
        ),
        const AppText(
          'To revoke system SMS permission, open Android Settings → Apps → My Expense Tracker → Permissions.',
        ),
      ],
    );
  }
}

class SyncPage extends StatefulWidget {
  const SyncPage({super.key});
  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  bool busy = false;
  Future<void> action(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    await perform(context, task);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final scope = LedgerScope.of(context);
    final store = scope.store;
    final g = scope.google;
    final s = store.settings;
    return PageBody(
      title: 'Google & Sheets synchronization',
      children: [
        if (busy) const LinearProgressIndicator(),
        const AppText('Use your spreadsheet template'),
        const AppText(
          'Import the supplied template into Google Sheets, deploy its Apps Script connector, then enter the web app URL and private sync key here. Google sign-in in the app is optional.',
        ),
        FilledButton.icon(
          icon: const Icon(Icons.link),
          label: AppText(
            g.webAppConnected
                ? 'Change Sheets web app'
                : 'Connect Sheets web app',
          ),
          onPressed: busy || store.demo
              ? null
              : () async {
                  final values = await fieldsDialog(
                    context,
                    'Connect Sheets web app',
                    {
                      'url': 'Web app URL ending in /exec',
                      'key': 'Private sync key',
                    },
                    initial: {'url': s['sheetsWebAppUrl'] as String? ?? ''},
                    obscureKeys: {'key'},
                  );
                  if (values != null && mounted) {
                    await action(
                      () => g.connectWebApp(values['url']!, values['key']!),
                    );
                  }
                },
        ),
        if (g.webAppConnected) ...[
          const AppText(
            'Connected through your private Sheets web app. Synchronize now to upload queued records or Restore & reconcile to retrieve records.',
          ),
          TextButton(
            onPressed: busy ? null : () => action(g.disconnectWebApp),
            child: const AppText('Disconnect Sheets web app'),
          ),
        ],
        const Divider(),
        const AppText('Optional Google OAuth connection'),
        AppText(
          s['googleConnected'] == true
              ? 'Connected: ${s['googleEmail']}'
              : 'Google is optional. Local expense tracking works offline.',
        ),
        FilledButton(
          onPressed: busy || store.demo
              ? null
              : () => action(() => g.connect()),
          child: const AppText('Connect Google for Sheets'),
        ),
        OutlinedButton(
          onPressed: busy || store.demo
              ? null
              : () => action(() => g.connect(gmail: true)),
          child: const AppText('Connect optional Gmail read access'),
        ),
        OutlinedButton(
          onPressed:
              busy ||
                  store.demo ||
                  g.webAppConnected ||
                  s['googleConnected'] != true
              ? null
              : () => action(() async {
                  await g.createSpreadsheet();
                }),
          child: const AppText('Create expense spreadsheet'),
        ),
        OutlinedButton(
          onPressed:
              busy ||
                  store.demo ||
                  g.webAppConnected ||
                  s['googleConnected'] != true
              ? null
              : () => action(() async {
                  final r = await fieldsDialog(
                    context,
                    'Select authorized spreadsheet',
                    {'id': 'Spreadsheet ID or URL'},
                  );
                  if (r != null) await g.selectSpreadsheet(r['id']!);
                }),
          child: const AppText('Select existing spreadsheet'),
        ),
        AppText('Spreadsheet: ${s['spreadsheetId'] ?? 'None selected'}'),
        if (!g.sheetsConnected)
          const AppText(
            'Connect your Sheets web app, or connect Google to create/select a spreadsheet. Local tracking and SMS do not need a spreadsheet.',
          ),
        TextButton(
          onPressed: s['spreadsheetId'] == null
              ? null
              : () => perform(context, () async {
                  await const MethodChannel('selavu/device').invokeMethod<void>(
                    'openUrl',
                    'https://docs.google.com/spreadsheets/d/${s['spreadsheetId']}',
                  );
                }),
          child: const AppText('Open spreadsheet'),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed:
                  busy || !g.sheetsConnected || s['spreadsheetId'] == null
                  ? null
                  : () => action(() => g.sync()),
              child: const AppText('Synchronize now'),
            ),
            OutlinedButton(
              onPressed:
                  busy || !g.sheetsConnected || s['spreadsheetId'] == null
                  ? null
                  : () => action(() async {
                      if (await confirm(
                        context,
                        'Restore from Sheets?',
                        'Cloud records will be reconciled by ID. Conflicting local edits will be shown for review.',
                      )) {
                        await g.sync(restore: true);
                      }
                    }),
              child: const AppText('Restore & reconcile'),
            ),
          ],
        ),
        AppText(
          'Last synchronized: ${s['lastSync'] ?? 'Never'}\nQueued changes: ${store.list('queue').length}\n${s['syncError'] ?? ''}',
        ),
        for (final conflict in store.list('conflicts'))
          Card(
            child: ListTile(
              title: AppText(
                'Conflict: ${(conflict['local'] as Map)['merchant'] ?? (conflict['local'] as Map)['name'] ?? conflict['kind']}',
              ),
              subtitle: const AppText(
                'This record changed locally and in Sheets.',
              ),
              trailing: PopupMenuButton<bool>(
                onSelected: (remote) => action(
                  () => g.resolve(conflict['id'] as String, useRemote: remote),
                ),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: false,
                    child: AppText('Keep local version'),
                  ),
                  PopupMenuItem(
                    value: true,
                    child: AppText('Use Sheet version'),
                  ),
                ],
              ),
            ),
          ),
        const Divider(),
        const AppText('Gmail transaction import'),
        for (final d in [7, 30, 90])
          OutlinedButton(
            onPressed: busy || s['gmailEnabled'] != true
                ? null
                : () => action(() => g.scanGmail(days: d)),
            child: AppText('Scan last $d days'),
          ),
        SwitchListTile(
          title: const AppText('Scan Gmail when opening app'),
          value: s['scanOnOpen'] == true,
          onChanged: (v) =>
              perform(context, () => store.updateSettings({'scanOnOpen': v})),
        ),
        ListTile(
          title: const AppText('Gmail sender and search filters'),
          subtitle: AppText(
            s['gmailQuery'] as String? ??
                'Transaction subjects and known bank senders',
          ),
          onTap: () => perform(context, () async {
            final r = await fieldsDialog(
              context,
              'Gmail search filter',
              {'query': 'Gmail search query (e.g. from:alerts@bank.example)'},
              initial: {'query': s['gmailQuery'] as String? ?? ''},
            );
            if (r != null) {
              await store.updateSettings({
                'gmailQuery': r['query']!.isEmpty ? null : r['query'],
              });
            }
          }),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => action(g.disconnect),
          child: const AppText('Disconnect Google and revoke access'),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () => action(() async {
                  if (!await confirm(
                    context,
                    'Delete cloud transactions?',
                    'This clears transaction rows from your selected spreadsheet. Local records are kept.',
                  )) {
                    return;
                  }
                  if (!context.mounted ||
                      !await confirm(
                        context,
                        'Confirm cloud deletion separately',
                        'Permanently clear cloud transaction rows now?',
                      )) {
                    return;
                  }
                  final id = s['spreadsheetId'];
                  if (id == null) {
                    throw StateError('Select a spreadsheet first');
                  }
                  await g.request(
                    'POST',
                    'https://sheets.googleapis.com/v4/spreadsheets/$id/values/Transactions!A2:T:clear',
                    body: {},
                  );
                }),
          child: AppText(
            'Delete cloud transaction rows',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        const AppText(
          'The Sheets web app needs no OAuth client ID in this app. Gmail still requires its separate Google OAuth setup. No raw email bodies, SMS text or receipt images are uploaded. Background work is best effort.',
        ),
      ],
    );
  }
}

class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key, this.onboarding = false});
  final bool onboarding;
  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage>
    with WidgetsBindingObserver {
  Map<String, dynamic> status = {};
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    try {
      final value = await SmsService.status();
      if (mounted) setState(() => status = value);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Permission status unavailable on this device.');
      }
    }
  }

  Future<void> action(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError ? e.message : 'Unable to complete setup. Check Android app permissions and retry.',
        );
      }
    } finally {
      await refresh();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = LedgerScope.of(context);
    final store = scope.store;
    final notificationsGranted = status['notificationsGranted'] == true;
    final smsGranted = status['smsGranted'] == true;
    return PageBody(
      title: 'SMS & notifications',
      children: [
        const Text(
          'Allow bank SMS detection and notifications to review transactions as they arrive. Detected payments always need your approval. SMS text is processed locally and is never uploaded.',
        ),
        if (busy) const LinearProgressIndicator(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    notificationsGranted &&
                            store.settings['notifications'] == true
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  ),
                  title: const Text('Notifications'),
                  subtitle: Text(
                    notificationsGranted
                        ? (store.settings['notifications'] == true
                              ? 'Enabled'
                              : 'Allowed by Android; disabled in the app')
                        : 'Permission not granted',
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy || store.demo
                        ? null
                        : () => action(() => scope.notifications.enable(store)),
                    child: const Text('Enable notifications'),
                  ),
                ),
                OutlinedButton(
                  onPressed: busy || store.demo
                      ? null
                      : () => action(() async {
                          await scope.notifications.enable(store);
                          if (store.settings['personality'] == 'Silent mode') {
                            throw StateError(
                              'Silent mode is on. Change the notification personality first.',
                            );
                          }
                          await scope.notifications.show(
                            store,
                            999,
                            'Test notification',
                            'Notifications are working. New bank SMS will appear in Pending approvals.',
                            approval: true,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Test notification sent. Check your notification tray.',
                                ),
                              ),
                            );
                          }
                        }),
                  child: const Text('Send test notification'),
                ),
                if (store.settings['personality'] == 'Silent mode')
                  const Text(
                    'Silent mode is on. Change notification personality to receive alerts.',
                  ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.sms_outlined),
                  title: const Text('Automatic SMS detection'),
                  subtitle: Text(
                    status['smsSupported'] != true
                        ? 'SMS is unavailable in this build/device'
                        : !smsGranted
                        ? 'SMS permission not granted'
                        : store.settings['smsEnabled'] == true
                        ? 'Enabled · incoming messages trigger a scan'
                        : 'Permission granted; detection is off',
                  ),
                ),
                const Text(
                  'Allow SMS when Android asks. You do not need to make this your default messaging app. Older messages can be imported separately.',
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy || store.demo || !Platform.isAndroid
                        ? null
                        : () => action(() => SmsService.enable(store)),
                    child: const Text('Enable SMS detection'),
                  ),
                ),
                if (store.settings['smsEnabled'] == true)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => action(() => SmsService.disable(store)),
                    child: const Text('Disable SMS detection'),
                  ),
                TextButton(
                  onPressed: () => openPage(context, const DetectionPage()),
                  child: const Text('Import older SMS or paste a message'),
                ),
              ],
            ),
          ),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (Platform.isAndroid)
          OutlinedButton.icon(
            onPressed: () => action(SmsService.openSettings),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open Android app settings'),
          ),
        if (widget.onboarding)
          TextButton(
            onPressed: () => action(() async {
              await store.updateSettings({'permissionsSetupVersion': 2});
              if (context.mounted) Navigator.pop(context);
            }),
            child: const Text('Continue'),
          ),
        const Text(
          'Android can delay background work. Force-stopping the app stops SMS detection until you open it again. SMS permissions may be unavailable on restricted devices.',
        ),
      ],
    );
  }
}
