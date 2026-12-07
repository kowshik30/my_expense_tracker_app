import 'features/planning/presentation/planning_extensions.dart';
import 'core/services/finance_tools.dart';
import 'core/localization/strings.dart';

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/notifications/sms_parser.dart';
import 'shared/repositories/ledger_store.dart';
import 'shared/models/models.dart';
import 'core/services/google_service.dart';
import 'core/services/notifications.dart';
import 'core/security/security.dart';
import 'core/utils/money.dart';
import 'core/services/background.dart';
import 'core/services/sms_service.dart';
import 'shared/widgets/common.dart';
import 'features/dashboard/presentation/dashboard_screen.dart';
import 'features/expenses/presentation/entry_form.dart';
import 'features/expenses/presentation/quick_expense_sheet.dart';
import 'features/transactions/presentation/transactions.dart';
import 'features/planning/presentation/planning.dart';
import 'features/reports/presentation/reports.dart';
import 'features/settings/presentation/settings.dart';

class MyExpenseTrackerApp extends ConsumerWidget {
  const MyExpenseTrackerApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(ledgerProvider)
      .when(
        data: (store) => LoadedApp(store: store),
        loading: () => MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
        ),
        error: (_, stack) => MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppText(
                    'Unable to open your encrypted ledger. Device storage may be locked. No records have been erased.',
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(ledgerProvider),
                    child: const AppText('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class LoadedApp extends StatefulWidget {
  const LoadedApp({super.key, required this.store});
  final LedgerStore store;
  @override
  State<LoadedApp> createState() => _LoadedAppState();
}

class _LoadedAppState extends State<LoadedApp> with WidgetsBindingObserver {
  late final GoogleService google = GoogleService(widget.store);
  final notifications = NotificationService();
  late final GoRouter router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, state) => AppShell(
          key: ValueKey(state.uri.queryParameters['home']),
          store: widget.store,
          quickAdd: state.uri.queryParameters['add'] == 'true',
        ),
      ),
      GoRoute(path: '/add', redirect: (context, state) => '/?add=true'),
      GoRoute(
        path: '/edit/:id',
        builder: (_, state) => EntryForm(
          entry: widget.store.entries
              .where((e) => e.id == state.pathParameters['id'])
              .firstOrNull,
        ),
      ),
      GoRoute(path: '/approvals', builder: (_, state) => const ApprovalsPage()),
      GoRoute(path: '/wishlist', builder: (_, state) => const WishlistPage()),
      GoRoute(
        path: '/splits',
        builder: (_, state) => const SplitExpensesPage(),
      ),
      GoRoute(
        path: '/smart-budget',
        builder: (_, state) => const SmartBudgetPage(),
      ),
      GoRoute(path: '/reports', builder: (_, state) => const ReportsPage()),
      GoRoute(
        path: '/subscriptions',
        builder: (_, state) => const RecurringPage(),
      ),
      GoRoute(path: '/tools', builder: (_, state) => const ToolsPage()),
    ],
  );
  StreamSubscription<List<ConnectivityResult>>? connectivity;
  Timer? midnight;
  bool resumeBusy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(updateWidget);
    if (Platform.isAndroid && !widget.store.demo) {
      const MethodChannel('selavu/device').setMethodCallHandler((call) async {
        if (call.method == 'smsScanFinished' && mounted) {
          await widget.store.reload();
        }
      });
    }
    unawaited(initialize());
  }

  Future<void> initialize() async {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await notifications.initialize(
          onOpen: (payload, action) async {
            await widget.store.reload();
            if (!mounted) return;
            if (payload?.startsWith('entry:') == true) {
              final id = payload!.substring(6);
              if (action == 'edit') {
                router.go('/edit/$id');
                return;
              }
              final entry = widget.store.entries
                  .where((e) => e.id == id)
                  .firstOrNull;
              // Mutating notification actions require review after unlocking if a lock is enabled.
              if (entry != null &&
                  widget.store.settings['pinEnabled'] != true &&
                  widget.store.settings['biometric'] != true) {
                if (action == 'reject') unawaited(widget.store.reject(entry));
                if (action == 'later') {
                  unawaited(widget.store.save(entry.copy()..status = 'later'));
                }
                if (action == 'log' &&
                    entry.possibleDuplicate.isEmpty &&
                    entry.type != 'refund') {
                  router.go('/edit/$id');
                  return;
                }
              }
            }
            final destination = notificationDestination(payload);
            router.go(
              destination == '/'
                  ? '/?home=${DateTime.now().microsecondsSinceEpoch}'
                  : destination,
            );
          },
        );
        await notifications.refreshReminders(widget.store);
      } catch (_) {
        await widget.store.updateSettings({
          'notificationError':
              'Notification setup unavailable. Review device permissions.',
        });
      }
      connectivity = Connectivity().onConnectivityChanged.listen((results) {
        if (!results.contains(ConnectivityResult.none)) {
          unawaited(syncQuietly());
        }
      });
    }
    widget.store.onDetected = (entry) async {
      await notifications.show(
        widget.store,
        entry.id.hashCode.abs() % 100000 + 500,
        'New transaction to review',
        '${entry.merchant}: ${Money.formatPaise(entry.amount)}. Choose Food, Snack, Groceries, Investment or Others below to add, or Reject.',
        payload: 'entry:${entry.id}',
        approval: true,
      );
    };
    widget.store.onConfirmed = (entry, newlyConfirmed) async {
      if (newlyConfirmed &&
          await FinanceActions(widget.store).matchRecurring(entry)) {
        await notifications.refreshReminders(widget.store);
      }
      try {
        await notifications.checkBudgets(
          widget.store,
          expense: newlyConfirmed ? entry : null,
        );
      } catch (_) {
        await widget.store.updateSettings({
          'notificationError': 'Budget alert could not be delivered.',
        });
      }
      unawaited(syncQuietly());
    };
    widget.store.onResolved = (entry) async {
      if (!notifications.ready) return;
      try {
        await notifications.plugin.cancel(
          id: entry.id.hashCode.abs() % 100000 + 500,
        );
      } catch (_) {
        /* Approval remains committed if Android cannot dismiss an old alert. */
      }
    };
    final now = indiaNow();
    final next = DateTime(now.year, now.month, now.day + 1);
    midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (mounted) widget.store.refresh();
      midnight = Timer.periodic(const Duration(days: 1), (_) {
        if (mounted) widget.store.refresh();
      });
    });
    if (Platform.isAndroid && widget.store.settings['smsEnabled'] == true) {
      try {
        await configureSmsBackground(true);
        await const MethodChannel('selavu/device')
            .invokeMethod<void>('setSmsEnabled', true);
      } catch (_) {
        await widget.store.updateSettings({
          'smsError': 'SMS access needs permission. Open Settings → SMS & notifications.',
        });
      }
    }
    if (widget.store.settings['background'] == true) {
      try {
        await configureBackground(true);
      } catch (_) {
        await widget.store.updateSettings({
          'backgroundError':
              'Background scheduling unavailable on this device.',
        });
      }
    }
    await resume();
  }

  void updateWidget() {
    if (!Platform.isAndroid || widget.store.demo) return;
    final stats = widget.store.stats();
    final show = widget.store.settings['widgetDetails'] == true;
    unawaited(
      const MethodChannel('selavu/device')
          .invokeMethod<void>('updateWidget', {
            'today': show
                ? 'Today: ${Money.formatPaise(stats.todaySpent)}'
                : 'Open My Expense Tracker',
            'remaining': show
                ? 'Remaining: ${Money.formatPaise(widget.store.budgets.dayLimit(stats.now) - stats.todaySpent)}'
                : 'Financial details hidden',
            'monthly': show
                ? 'Calendar month: ${Money.formatPaise(stats.monthlySpent)}'
                : 'Financial details hidden',
            'monthRemaining': show
                ? 'Cycle remaining: ${Money.formatPaise(SmartBudget(widget.store).remaining)}'
                : 'Open My Expense Tracker',
            'theme': widget.store.settings['theme'] ?? 'Light',
            'day': dayKey(stats.now),
          })
          .catchError((Object _) {}),
    );
  }

  @override
  void didChangePlatformBrightness() => updateWidget();

  Future<void> syncQuietly() async {
    if (!google.sheetsConnected ||
        widget.store.settings['spreadsheetId'] == null) {
      return;
    }
    try {
      await google.sync(automatic: true);
    } catch (_) {
      /* A sanitized, persistent error is exposed on the sync screen. */
    }
  }

  Future<void> resume() async {
    if (resumeBusy) return;
    resumeBusy = true;
    try {
      if (Platform.isAndroid && widget.store.settings['smsEnabled'] == true) {
        try {
          await SmsService.scan(widget.store, automatic: true);
        } catch (_) {
          await widget.store.updateSettings({
            'smsError':
                'SMS permission unavailable. Paste or share remains available.',
          });
        }
      }
      await notifications.summaries(widget.store);
      await syncQuietly();
      if (widget.store.settings['scanOnOpen'] == true &&
          widget.store.settings['gmailEnabled'] == true) {
        try {
          await google.scanGmail();
        } catch (_) {
          await widget.store.updateSettings({
            'emailError': 'Email scan needs connectivity or renewed Google authorization.',
          });
        }
      }
      if (Platform.isAndroid || Platform.isIOS) {
        try {
          if (Platform.isAndroid &&
              await const MethodChannel('selavu/device')
                      .invokeMethod<bool>('widgetAdd') ==
                  true) {
            router.go('/add');
          }
          final text = await const MethodChannel('selavu/device')
              .invokeMethod<String>('sharedText');
          if (text != null) {
            final parsed = SmsTransactionParser().parse(text);
            if (parsed != null) {
              await widget.store.ingest(
                parsed.toEntry(source: 'share', sourceId: ''),
              );
              router.go('/approvals');
            }
          }
        } catch (_) {
          /* Share intake is optional. */
        }
      }
    } finally {
      resumeBusy = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.store.reload().then((_) => resume()));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid && !widget.store.demo) {
      const MethodChannel('selavu/device').setMethodCallHandler(null);
    }
    widget.store.removeListener(updateWidget);
    connectivity?.cancel();
    midnight?.cancel();
    widget.store.onConfirmed = null;
    widget.store.onResolved = null;
    widget.store.onDetected = null;
    google.dispose();
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => MaterialApp.router(
      title: 'My Expense Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: AppTheme.modeFor(widget.store.settings['theme']),
      routerConfig: router,
      builder: (context, child) => LedgerScope(
        store: widget.store,
        google: google,
        notifications: notifications,
        child: LanguageScope(
          language: 'English',
          child: SecurityGate(store: widget.store, child: child!),
        ),
      ),
    ),
  );
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store, this.quickAdd = false});
  final bool quickAdd;
  final LedgerStore store;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  bool permissionSetupScheduled = false;
  @override
  void initState() {
    super.initState();
    if (widget.quickAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showQuickExpenseSheet(context);
        if (mounted) context.go('/');
      });
    }
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.quickAdd && !oldWidget.quickAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showQuickExpenseSheet(context);
        if (mounted) context.go('/');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    if (store.settings['onboarded'] != true) return Onboarding(store: store);
    if (!permissionSetupScheduled &&
        !store.demo &&
        (Platform.isAndroid || Platform.isIOS) &&
        store.settings['permissionsSetupVersion'] != 2) {
      permissionSetupScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openPage(context, const PermissionsPage(onboarding: true));
      });
    }
    const lang = 'English';
    final labels = lang == 'Tamil'
        ? ['முகப்பு', 'வரலாறு', 'பட்ஜெட்', 'அமைப்புகள்']
        : ['Home', 'History', 'Budgets', 'Settings'];
    final pending = store.entries.any(
      (e) => !e.deleted && ['pending', 'later'].contains(e.status),
    );
    final pages = [
      const HomePage(),
      const TransactionsPage(),
      const BudgetsPage(),
      const SettingsPage(),
    ];
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant
                  .withValues(alpha: .7),
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) {
            HapticFeedback.selectionClick();
            setState(() => index = i);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined, size: 23),
              selectedIcon: const Icon(Icons.home_rounded, size: 23),
              label: labels[0],
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: pending,
                smallSize: 6,
                child: const Icon(Icons.receipt_long_outlined, size: 23),
              ),
              selectedIcon: Badge(
                isLabelVisible: pending,
                smallSize: 6,
                child: const Icon(Icons.receipt_long_rounded, size: 23),
              ),
              label: labels[1],
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 23),
              selectedIcon: const Icon(
                Icons.account_balance_wallet_rounded,
                size: 23,
              ),
              label: labels[2],
            ),
            NavigationDestination(
              icon: const Icon(Icons.tune_outlined, size: 23),
              selectedIcon: const Icon(Icons.tune_rounded, size: 23),
              label: labels[3],
            ),
          ],
        ),
      ),
    );
  }
}

class Onboarding extends StatelessWidget {
  const Onboarding({super.key, required this.store});
  final LedgerStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.savings_outlined, size: 64),
                const SizedBox(height: 24),
                AppText(
                  'My Expense Tracker',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const AppText('Your money, at a glance.'),
                const SizedBox(height: 16),
                const AppText(
                  'Understand your spending, approve detected payments, and give your money a plan.\n\nYour mobile ledger is encrypted. Google, Gmail, SMS, biometrics, and notifications are optional. Amounts use INR and days use Asia/Kolkata.',
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => perform(
                    context,
                    () => store.updateSettings({
                      'onboarded': true,
                      'hideSensitive': true,
                      'notifications': false,
                    }),
                  ),
                  child: const AppText('Start with an empty private ledger'),
                ),
                if (!kReleaseMode)
                  OutlinedButton(
                    onPressed: () => perform(context, () async {
                      final demo = LedgerStore(
                        AppDatabase.inMemory(),
                        DemoCipher(),
                        demo: true,
                      );
                      await demo.open();
                      if (context.mounted) {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => DemoHost(store: demo),
                          ),
                        );
                      }
                      demo.dispose();
                    }),
                    child: const AppText('Explore isolated demo'),
                  ),
                const SizedBox(height: 12),
                const AppText('You can connect Google later from Settings.'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class DemoHost extends StatelessWidget {
  const DemoHost({super.key, required this.store});
  final LedgerStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const AppText('Demo · close to return to your ledger'),
    ),
    body: LoadedApp(store: store),
  );
}
