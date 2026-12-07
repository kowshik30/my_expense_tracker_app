import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/common.dart';

class AppearanceSection extends StatelessWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context) {
    final store = LedgerScope.of(context).store;
    final selected = switch (AppTheme.modeFor(store.settings['theme'])) {
      ThemeMode.dark => 'Dark',
      ThemeMode.light => 'Light',
      ThemeMode.system =>
        Theme.of(context).brightness == Brightness.dark ? 'Dark' : 'Light',
    };
    final colors = AppTheme.colors(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Appearance',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final mode in ['Light', 'Dark'])
                Semantics(
                  selected: selected == mode,
                  child: ListTile(
                    key: ValueKey('appearance-$mode'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    selected: selected == mode,
                    selectedColor: colors.text,
                    textColor: colors.text,
                    subtitleTextStyle: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.secondaryText, height: 1.5),
                    selectedTileColor: colors.accent,
                    leading: Icon(
                      mode == 'Light'
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      color: selected == mode
                          ? colors.primary
                          : colors.secondaryText,
                    ),
                    title: Text('$mode Mode'),
                    subtitle: Text(
                      mode == 'Light' ? 'Modern Emerald' : 'Midnight Emerald',
                    ),
                    trailing: selected == mode
                        ? Icon(
                            Icons.check_circle_outline,
                            color: colors.primary,
                          )
                        : null,
                    onTap: () => perform(
                      context,
                      () => store.updateSettings({'theme': mode}),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
