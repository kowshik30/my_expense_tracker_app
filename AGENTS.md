# Project guide for future agents

This is the single project-level agent guide for **My Expense Tracker**. Read it before changing the app. The user's current request takes precedence over this guide. Keep this file current when architecture, design decisions or workflows change; avoid creating duplicate agent guides.

## Product and current baseline

- Improve the existing app rather than rebuilding it. Reuse working features and preserve user data and preferences.
- Android-first Flutter/Dart, Material 3, Manrope typography, Riverpod dependency injection and GoRouter navigation. Check `pubspec.yaml` and `pubspec.lock` for current versions; avoid unrelated dependency upgrades.
- Application interface and reports are **English**. Notification language is independent. Currency is **INR**, stored as integer **paise**. Calendar calculations use **Asia/Kolkata** through the existing date helpers.
- Preserve production Android ID `com.example.my_expense_tracker` and the existing signing identity. Debug builds use `.preview`.
- Baseline as of 7 December 2026: **1.4.0+12**, 167 passing unit/widget tests, clean static analysis, twelve Emerald UI captures and verified instant/persisted appearance selection. This is historical evidence, not a substitute for checking later changes.
- Latest release: **1.4.1+13**, reviewed readability fixes. Build/signature/permissions/checksum verified; unit tests were not rerun per user request. APK: `outputs/readability-update/My-Expense-Tracker-1.4.1.apk`.
- Earlier Emerald baseline package: `outputs/emerald-themes/`. Screenshots: `artifacts/emerald-themes/index.html`. Earlier README sections describe older releases; use current source and the latest release sections when they differ.

## Navigation and visual rules

Keep exactly four primary tabs: **Home, History, Budgets, Settings**. Put advanced features in secondary pages.

Home must retain only three primary content sections:

1. Today's/selectable-date spending donut.
2. Calendar-month spending bar chart.
3. Add Expense button.

Do not add account balances, income cards, banners, financial scores or planning summaries to Home without a new user request.

The current design has two selectable themes, centralized in `lib/core/theme/app_theme.dart` as a `FinanceColors` theme extension:

| Token | Modern Emerald (Light) | Midnight Emerald (Dark) |
| --- | --- | --- |
| Primary / income | `#047857` | `#34D399` |
| Secondary | `#10B981` | `#10B981` |
| Accent background | `#D1FAE5` | `#064E3B` |
| Background | `#F8FAFC` | `#0F172A` |
| Cards / surfaces | `#FFFFFF` | `#1E293B` |
| Primary text | `#0F172A` | `#F8FAFC` |
| Secondary text | `#334155` | `#CBD5E1` |
| Expenses | `#DC2626` | `#F87171` |
| Warning | `#B45309` | `#FBBF24` |
| Borders | `#E2E8F0` | `#334155` |

Read `AppTheme.colors(context)` / `Theme.of(context).colorScheme` at build time; do not use static light-only colours in charts or financial states. New/unset preferences default to Light Mode, independently of OS mode. Settings → Appearance has Light Mode / Modern Emerald and Dark Mode / Midnight Emerald. Choices persist in `LedgerStore.settings['theme']` and update the existing app immediately. An explicitly stored legacy System preference remains supported until a user selects Light or Dark. Do not reset saved Dark preferences during upgrades.

Use Manrope, rounded corners, subtle token-coloured borders, generous spacing and readable contrast. Native Android counterparts live in `packages/selavu_device/android/src/main/res/values/finance_colors.xml`. Widgets receive the saved theme through the device bridge, including background refreshes; notification text follows the OS notification surface for contrast.

Spending Analytics has four overview metrics, separate chart cards, a seven-column calendar and expandable additional details. Preserve date/category drilldowns and existing metrics. Avoid dense metric grids, fixed heights for variable text, and overflowing chart legends. Check narrow screens, tablets and doubled text size. Shared chart presentation lives in `lib/shared/widgets/category_spending_card.dart`.

Also consider Android widgets, launch resources and native notification text when changing colours; Flutter's theme does not style those automatically.

## Architecture map

| Area | Main sources |
| --- | --- |
| App startup, navigation, confirmation callbacks | `lib/main.dart`, `lib/app.dart` |
| Entry types, budgets, dates, currency | `lib/shared/models/models.dart`, `lib/core/utils/money.dart` |
| Authoritative encrypted records and migrations | `lib/shared/repositories/ledger_store.dart`, `lib/core/database/app_database.dart` |
| Accounts, savings allocations, local insights | `lib/core/services/financial_foundation.dart` |
| Recurrence, splits, settlements, affordability | `lib/core/services/finance_tools.dart` |
| Home and Spending Analytics | `lib/features/dashboard/presentation/` |
| Financial planning and reports | `lib/features/planning/presentation/`, `lib/features/reports/presentation/` |
| Notification copy and delivery | `lib/core/notifications/roman_notifications.dart`, `lib/core/services/notifications.dart` |
| SMS/email parsing and background work | `lib/core/notifications/`, `lib/core/services/sms_service.dart`, `lib/core/services/background.dart` |
| Sheets/Gmail transport | `lib/core/services/google_service.dart`, `lib/core/services/sheets_web_app.dart` |
| Android native bridge and approval controls | `packages/selavu_device/` |
| Android home widget | `android/app/src/main/kotlin/com/example/my_expense_tracker/SelavuWidget.kt` |

Inspect existing callers before adding parallel implementations. Some feature directories and README descriptions are historical; follow the active app routes and repository.

## Financial accuracy and data safety

- `LedgerStore` is the source of truth. The active database uses `records(kind, id, payload)`, with encrypted mobile payloads. Prototype Drift tables remain for migration/rollback; do not replace them with a second active ledger.
- Preserve stable IDs, tombstones, queued writes, audit records and rejected-detection identifiers. Use non-destructive migrations and atomic operations for linked records. Do not hand-edit generated database code.
- Use integer paise for money calculations. Keep consumption, genuine income, cash movement and savings allocation separate.
- Transfers between owned accounts, ATM withdrawals, card repayments, investments, borrowing, lending and settlements must not become ordinary consumption or salary income. Ambiguous detected credits require review.
- Splits distinguish personal share, full cash paid and receivables. Settlements must not duplicate expenses or income.
- Validate linked refunds against the original purchase and prior refunds. Preserve refund dates for cash flow. Investments count toward cash-outflow budgets only when configured.
- Salary-cycle budgets differ from calendar-month charts. Include today in remaining-day calculations; reserve unpaid commitments without counting confirmed payments twice.
- Savings goals distinguish actual linked contributions from virtual allocations. Prevent double allocation. Unused budgets and skipped wishlist purchases are not actual savings or income.
- Never overwrite real records with preview data. `DemoCipher`, `lib/preview.dart`, `lib/preview_data.dart` and synthetic fixtures are for isolated demos/tests, not production storage. Release target is `lib/main.dart`.
- Do not print, commit or package signing credentials, private sync keys, OAuth tokens, encryption keys, PIN data or personal financial exports. Keep receipt images private and encrypted; preserve account masking and app-lock behaviour.

## Notification behaviour to preserve

- Notifications are local: `flutter_local_notifications`, Android `NotificationManager` for custom category controls, and WorkManager for supported background checks. No push server or runtime translation service is needed.
- Automatic SMS/Gmail detections enter pending approval. Manual expenses, pasted messages and historical imports should not generate detection alerts. Confirmed expenses can still trigger budget alerts.
- Debit and credit parsing both matter. Keep the supplied Canara `Dr. INR` and multiline HDFC `Sent Rs.` regression cases working. Ignore OTPs, failures and irrelevant alerts.
- Expanded Android approval supports configurable categories; defaults are Food, Snack, Groceries, Investment and Others, plus Reject. Preserve amount/details, editing/type/account review, stale-notification dismissal, idempotent taps and authentication when app lock is enabled.
- Budget notification taps open **Home**, not pending approvals. Preserve varied alerts for each new expense after the daily limit, with existing grouping, threshold deduplication and user controls.
- Spending alerts select from **50 complete funny dialogues per language**: English, Romanized Tamil, Kannada, Hindi and Telugu. Random Mix selects from those actual local language pools. Do not construct them by wrapping an English sentence or translating at runtime.
- Source dialogue lists: `tools/notification_catalog/budget_dialogues.json`. Generator: `node tools/notification_catalog/build.mjs`. Generated assets: `assets/notifications/*.json`. Update the source/generator and regenerate assets together.
- Recent IDs persist per language in `budgetDialogueRecentIds`; the last 49 unique selections are excluded from each 50-line pool, shared across spending events. Preview and Send Test Notification also advance the selection.
- Do not restore spending-message prefixes, advice suffixes, threshold titles or appended amount summaries. The title is the app name; the body is the chosen dialogue plus one optional contextual emoji.
- Emoji rendering and its whitelist are centralized in `RomanNotifications`. Unset preferences default to enabled; explicit off stays off. Apply the setting consistently to previews, immediate alerts and scheduled reminders. Never let emoji sanitization replace valid messages with generic fallback text.
- Keep the UI and action buttons English, sanitize dynamic notification text to supported Roman script, and preserve original data in storage. Regional templates remain flagged for native-speaker review; do not claim unperformed linguistic validation.

## Google Sheets and external integrations

- Preserve both OAuth and the user-owned Apps Script URL/private-key transport. The connector does not require an Android OAuth client ID; Gmail still requires configured Google OAuth. Do not invent working client configuration or claim live-account tests without actually performing them.
- Maintain a single authoritative Transactions tab; other tabs are supporting data. Current schema has 20 data tabs, plus the workbook's Start Here guide.
- Optional simple workbook: `outputs/simple-sheets/`, generated with `node tools/sheets_connector/build_template.mjs --simple`. Four reader pages (Daily Spend, Monthly Chart, Liabilities, Investments) retain the twenty sync tabs hidden after setup. `simplifyWorkbook` upgrades an existing sheet without replacing it; web-app transaction/category writes refresh the two report pages. Liabilities is explicitly a manual sheet-only tracker, not app-synced. Never delete backend columns to simplify the presentation. OAuth/direct sheet edits need the Refresh simple pages menu action.
- Connector source: `tools/sheets_connector/connector.js`; schema: `tools/sheets_connector/schema.json`; workbook/script builder: `tools/sheets_connector/build_template.mjs`. Delivered script: `outputs/sheets-sync/Code.gs`. Keep app headers, source schema and generated script consistent.
- Run `node --test tools/sheets_connector/connector.test.mjs` for connector changes. For workbook edits, follow the available spreadsheet skill and reuse the builder rather than manually patching an XLSX archive.
- Preserve encoded-range handling, authentication, formula-injection protection, non-blocking setup, stable IDs, conflict handling, deletion sync, persistent queues and retry/backoff.
- Existing spreadsheet upgrades must retain rows, IDs, the private key and the deployment URL. Add missing tabs through setup and redeploy the script; do not replace an existing sheet with the blank template.
- Never sync raw SMS/email bodies, receipt images, full account numbers or secrets. Notification preference backup is opt in. Sheets relies on Google account/sharing security; do not claim application-level end-to-end encryption.

## Validation workflow

Current user review workflow: for visual/theme adjustments, make the change and hot reload the existing debug app for review. Do not run unit tests or build/package an APK automatically for each iteration. Wait for the user's approval or request before tests/release builds. Do not bump versions or replace release artifacts during this review phase. A Flutter debug session can be hot reloaded with SIGUSR1; identify the correct running process/device first.

Readability: use WCAG 2.2 contrast guidance (AA normal text at least 4.5:1; target at least 7:1 for reading text). Paragraph text is 16 logical pixels with about 1.55–1.6 line height; supporting descriptions are at least 14 with 1.55 line height. Keep full-opacity text, wrapping and system text scaling; avoid faint grey or small dense paragraphs. Semantic state colours must retain readable contrast against their actual background.

When testing is requested/approved, run checks appropriate to the change. Documentation-only changes do not need an app rebuild. Format changed Dart files, and keep existing test expectations aligned with intentional palette updates.

```sh
flutter pub get
flutter analyze
flutter test
git diff --check
```

Useful regressions include `test/financial_foundation_test.dart`, `test/finance_tools_test.dart`, `test/notifications_test.dart`, `test/roman_notifications_test.dart`, `test/appearance_test.dart`, and the ledger/sync/widget tests.

For Android UI changes, use the isolated preview and inspect actual screenshots:

```sh
ORG_GRADLE_PROJECT_enableSms=true flutter drive \
  --driver=test_driver/emerald_driver.dart \
  --target=integration_test/emerald_preview_test.dart -d DEVICE_ID
```

Notification integration uses `integration_test/notification_dialogues_test.dart` with `test_driver/notification_dialogues_driver.dart`. Set `ANDROID_ADB` to the adb executable and `ANDROID_SERIAL` to the device ID. The driver grants notification permission to the isolated `.preview` package after installation. When localhost proxying interferes, set both `NO_PROXY` and `no_proxy` to `localhost,127.0.0.1,::1`.

Run Flutter Android targets sequentially: debug/integration and release builds share generated plugin registration. After an integration target, use a normal release build with dependency resolution, not `--no-pub`, to avoid packaging the integration-test registrant.

Local SDK locations used in this workspace are `/home/gowshik/flutter/bin/flutter` and `/home/gowshik/Android/Sdk/`; verify their availability rather than assuming every machine uses these paths. Emulator IDs are not permanent. Do not run synthetic tests against a user's production ledger.

## Release and handoff

- Build when requested or authorized in the current conversation. Reuse valid existing approval instead of asking repeatedly; this guide itself is not blanket permission for future builds or publication.
- Preserve the signing identity, application ID and requested SMS variant. Increment version/build numbers for a new delivered release; do not bump them for unrelated documentation edits.
- Established SMS-enabled sideload build:

  ```sh
  ORG_GRADLE_PROJECT_enableSms=true flutter build apk --release --target lib/main.dart
  ```

- Output: `build/app/outputs/flutter-apk/app-release.apk`. Only copy/package it after the build succeeds and its version is verified; an older APK can remain there after a failed build.
- Verify signing against the prior release using `apksigner`, and version/ID/permissions/non-debuggable status using `aapt` or equivalent tools. Preserve READ_SMS/RECEIVE_SMS for the SMS-enabled variant; do not add microphone/voice permissions.
- On an isolated device, verify `adb install -r` and startup. Install over the existing app; do not uninstall or clear production data to make an update pass.
- Put new deliverables in a clearly named `outputs/` directory. Include release notes, checksums and relevant review evidence; verify ZIP member hashes against the delivered APK/files. Do not overwrite earlier release artifacts or user-staged files unnecessarily.
- Preserve unrelated work and staging. Do not commit, reset, force-push or publish unless requested.
- Report what changed, the actual checks performed, download paths and material limits. Distinguish synthetic/emulator tests from live Google/Gmail, physical-device and native-speaker validation. Keep user updates concise and finish authorized work rather than stopping at a plan.
