import '../../core/localization/strings.dart';

import 'package:flutter/material.dart';

import '../repositories/ledger_store.dart';
import '../../core/services/google_service.dart';
import '../../core/services/notifications.dart';
import '../../core/services/action_error.dart';

class LedgerScope extends InheritedNotifier<LedgerStore> {
  const LedgerScope({
    super.key,
    required this.store,
    required this.google,
    required this.notifications,
    required super.child,
  }) : super(notifier: store);
  final LedgerStore store;
  final GoogleService google;
  final NotificationService notifications;
  static LedgerScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LedgerScope>()!;
}

Future<void> perform(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (context.mounted && success != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: AppText(success)));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: AppText(actionErrorMessage(error))));
    }
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: AppText(title),
        content: AppText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const AppText('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const AppText('Confirm'),
          ),
        ],
      ),
    ) ??
    false;
Future<Map<String, String>?> fieldsDialog(
  BuildContext context,
  String title,
  Map<String, String> fields, {
  Map<String, String> initial = const {},
  Set<String> obscureKeys = const {},
}) async {
  final controllers = {
    for (final f in fields.entries)
      f.key: TextEditingController(text: initial[f.key] ?? ''),
  };
  final result = await showDialog<Map<String, String>>(
    context: context,
    builder: (c) => AlertDialog(
      title: AppText(title),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in fields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: controllers[f.key],
                    obscureText: obscureKeys.contains(f.key),
                    autocorrect: !obscureKeys.contains(f.key),
                    enableSuggestions: !obscureKeys.contains(f.key),
                    decoration: InputDecoration(labelText: f.value),
                    keyboardType:
                        ['amount', 'target', 'saved', 'limit'].contains(f.key)
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.text,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const AppText('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, {
            for (final e in controllers.entries) e.key: e.value.text.trim(),
          }),
          child: const AppText('Save'),
        ),
      ],
    ),
  );
  // Dialog route animations may still be using its controllers during this frame.
  await Future<void>.delayed(const Duration(milliseconds: 250));
  for (final c in controllers.values) {
    c.dispose();
  }
  return result;
}

class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.floatingActionButton,
    this.spacing = 10,
  });
  final String title;
  final List<Widget> children, actions;
  final Widget? floatingActionButton;
  final double spacing;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: AppText(title), actions: actions),
    floatingActionButton: floatingActionButton,
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            itemCount: children.length,
            separatorBuilder: (_, index) => SizedBox(height: spacing),
            itemBuilder: (_, index) => children[index],
          ),
        ),
      ),
    ),
  );
}

class Metric extends StatelessWidget {
  const Metric(this.title, this.value, {super.key, this.color, this.subtitle});
  final String title, value;
  final String? subtitle;
  final Color? color;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          AppText(
            value,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800, color: color),
          ),
          if (subtitle != null) AppText(subtitle!),
        ],
      ),
    ),
  );
}

Widget empty(String message) => Padding(
  padding: const EdgeInsets.all(28),
  child: Center(child: AppText(message, textAlign: TextAlign.center)),
);
Future<T?> openPage<T>(BuildContext context, Widget page) => Navigator.push<T>(
  context,
  MaterialPageRoute<T>(
    builder: (_) => LedgerScope(
      store: LedgerScope.of(context).store,
      google: LedgerScope.of(context).google,
      notifications: LedgerScope.of(context).notifications,
      child: page,
    ),
  ),
);
Color budgetColor(BuildContext context, int spent, int limit) => spent >= limit
    ? Theme.of(context).colorScheme.error
    : spent * 100 >= limit * 75
    ? Theme.of(context).colorScheme.tertiary
    : Theme.of(context).colorScheme.primary;
