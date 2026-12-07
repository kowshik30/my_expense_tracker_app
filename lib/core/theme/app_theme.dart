import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;

@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.background,
    required this.surface,
    required this.text,
    required this.secondaryText,
    required this.income,
    required this.expenses,
    required this.warning,
    required this.border,
  });
  final Color primary,
      secondary,
      accent,
      background,
      surface,
      text,
      secondaryText,
      income,
      expenses,
      warning,
      border;
  Color get chart => primary;
  Color get chartBar =>
      Color.alphaBlend(primary.withValues(alpha: .75), background);
  List<Color> get chartColors => [
    primary,
    secondary,
    const Color(0xFF0EA5E9),
    const Color(0xFF8B5CF6),
    warning,
    const Color(0xFFDB2777),
  ];
  @override
  FinanceColors copyWith({
    Color? primary,
    Color? secondary,
    Color? accent,
    Color? background,
    Color? surface,
    Color? text,
    Color? secondaryText,
    Color? income,
    Color? expenses,
    Color? warning,
    Color? border,
  }) => FinanceColors(
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    accent: accent ?? this.accent,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    text: text ?? this.text,
    secondaryText: secondaryText ?? this.secondaryText,
    income: income ?? this.income,
    expenses: expenses ?? this.expenses,
    warning: warning ?? this.warning,
    border: border ?? this.border,
  );
  @override
  FinanceColors lerp(covariant FinanceColors? other, double t) {
    if (other == null) return this;
    Color blend(Color a, Color b) => Color.lerp(a, b, t)!;
    return FinanceColors(
      primary: blend(primary, other.primary),
      secondary: blend(secondary, other.secondary),
      accent: blend(accent, other.accent),
      background: blend(background, other.background),
      surface: blend(surface, other.surface),
      text: blend(text, other.text),
      secondaryText: blend(secondaryText, other.secondaryText),
      income: blend(income, other.income),
      expenses: blend(expenses, other.expenses),
      warning: blend(warning, other.warning),
      border: blend(border, other.border),
    );
  }
}

class AppTheme {
  static FinanceColors get modernEmerald => const FinanceColors(
    primary: Color(0xFF047857),
    secondary: Color(0xFF10B981),
    accent: Color(0xFFD1FAE5),
    background: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    text: Color(0xFF0F172A),
    secondaryText: Color(0xFF334155),
    income: Color(0xFF047857),
    expenses: Color(0xFFDC2626),
    warning: Color(0xFFB45309),
    border: Color(0xFFE2E8F0),
  );
  static FinanceColors get midnightEmerald => const FinanceColors(
    primary: Color(0xFF34D399),
    secondary: Color(0xFF10B981),
    accent: Color(0xFF064E3B),
    background: Color(0xFF0F172A),
    surface: Color(0xFF1E293B),
    text: Color(0xFFF8FAFC),
    secondaryText: Color(0xFFCBD5E1),
    income: Color(0xFF34D399),
    expenses: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    border: Color(0xFF334155),
  );
  static FinanceColors colors(BuildContext context) =>
      Theme.of(context).extension<FinanceColors>() ??
      (Theme.of(context).brightness == Brightness.dark
          ? midnightEmerald
          : modernEmerald);
  // Retain an explicitly stored System preference from earlier versions.
  static ThemeMode modeFor(Object? preference) => switch (preference) {
    'Dark' => ThemeMode.dark,
    'System' => ThemeMode.system,
    _ => ThemeMode.light,
  };
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);
  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = dark ? midnightEmerald : modernEmerald;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.primary,
          brightness: brightness,
        ).copyWith(
          primary: colors.primary,
          onPrimary: dark ? colors.background : Colors.white,
          secondary: colors.secondary,
          onSecondary: modernEmerald.text,
          primaryContainer: colors.accent,
          onPrimaryContainer: colors.text,
          secondaryContainer: colors.accent,
          onSecondaryContainer: colors.text,
          tertiary: colors.warning,
          onTertiary: dark ? colors.background : Colors.white,
          error: colors.expenses,
          onError: dark ? colors.background : Colors.white,
          surface: colors.surface,
          onSurface: colors.text,
          onSurfaceVariant: colors.secondaryText,
          surfaceContainerLowest: colors.surface,
          surfaceContainerLow: colors.surface,
          surfaceContainer: colors.surface,
          surfaceContainerHigh: colors.surface,
          surfaceContainerHighest: colors.accent,
          outline: colors.border,
          outlineVariant: colors.border,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Manrope',
      scaffoldBackgroundColor: colors.background,
      extensions: [colors],
    );
    final readableText = base.textTheme.apply(
      bodyColor: colors.text,
      displayColor: colors.text,
    );
    return base.copyWith(
      textTheme: readableText.copyWith(
        headlineLarge: readableText.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -1.4,
        ),
        headlineMedium: readableText.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
        titleLarge: readableText.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -.6,
        ),
        titleMedium: readableText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -.3,
        ),
        bodyLarge: readableText.bodyLarge?.copyWith(
          fontSize: 16,
          height: 1.6,
          letterSpacing: .15,
          color: colors.text,
        ),
        bodyMedium: readableText.bodyMedium?.copyWith(
          fontSize: 16,
          height: 1.55,
          letterSpacing: .15,
          color: colors.text,
        ),
        bodySmall: readableText.bodySmall?.copyWith(
          fontSize: 14,
          height: 1.55,
          letterSpacing: .15,
          color: colors.text,
        ),
        labelLarge: readableText.labelLarge?.copyWith(
          color: colors.text,
          height: 1.4,
        ),
        labelMedium: readableText.labelMedium?.copyWith(
          color: colors.secondaryText,
          height: 1.4,
        ),
        labelSmall: readableText.labelSmall?.copyWith(
          color: colors.secondaryText,
          height: 1.4,
        ),
      ),
      listTileTheme: ListTileThemeData(
        textColor: colors.text,
        iconColor: colors.secondaryText,
        titleTextStyle: readableText.bodyLarge?.copyWith(
          fontSize: 16,
          height: 1.45,
          color: colors.text,
        ),
        subtitleTextStyle: readableText.bodySmall?.copyWith(
          fontSize: 14,
          height: 1.55,
          color: colors.secondaryText,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: base.scaffoldBackgroundColor,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 24,
        titleTextStyle: TextStyle(
          fontFamily: 'Manrope',
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -.7,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        hintStyle: TextStyle(color: colors.secondaryText, height: 1.5),
        helperStyle: TextStyle(color: colors.text, fontSize: 14, height: 1.5),
        errorStyle: TextStyle(color: scheme.error, fontSize: 14, height: 1.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.accent,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Manrope',
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.border),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 24,
        thickness: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: colors.accent,
        circularTrackColor: colors.accent,
        borderRadius: BorderRadius.circular(8),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
