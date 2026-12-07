# My Expense Tracker 1.4.0 — Emerald Themes

Install the signed APK over the existing app without uninstalling. No spreadsheet or connector update is required.

Settings → Appearance offers Light Mode (Modern Emerald) and Dark Mode (Midnight Emerald). Selection applies immediately, stays on the current screen, and is saved across sessions. An unset preference defaults to Light Mode even on a dark-mode device. Existing Dark preferences are preserved; an explicit legacy System preference remains compatible until you choose Light or Dark.

All requested palette values are centralized in FinanceColors in lib/core/theme/app_theme.dart. Charts resolve the selected theme, financial colours distinguish income/expenses/warnings, and cards, forms, dialogs, buttons, navigation and native widget colours match the new design. Native Android palette resources are in packages/selavu_device/android/src/main/res/values/finance_colors.xml. Manrope, rounded corners, subtle borders and existing screen structures are retained.

Validation: 167 unit/widget tests pass and static analysis is clean. Tests cover exact light/dark palettes, readable normal-text contrast, Light default on a dark device, instant selection without restarting app state, a saved Dark setting after database close/reopen, unchanged transaction contents, and narrow/large-text analytics layouts. The Android walkthrough exercises both modes, switching back to Light, existing navigation, charts, forms and date-picker opening/dismissal. The gallery contains twelve screen captures from an isolated synthetic ledger.

Financial data, ledger schema, business rules, notification messages and Sheets transport remain unchanged. Theme state uses the existing encrypted settings record. Android widgets receive the selected app theme; native notification text follows OS notification surfaces for contrast.
