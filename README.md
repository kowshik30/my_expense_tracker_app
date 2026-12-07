# My Expense Tracker

Android-first Flutter expense tracker with a local Drift/SQLite ledger, integer paise amounts, Riverpod dependency injection, GoRouter navigation, and optional Google APIs. No paid backend or service-account key is required.

## Implemented

- Empty-ledger onboarding; explicitly isolated synthetic demo. Desktop runs an ephemeral demo because production device encryption is mobile-specific.
- Material 3 light/dark/system themes, Tamil/Tanglish/English navigation and common UI strings, responsive dashboard cards, and accessible standard controls.
- Manual expense, income, refund, transfer, and investment entries; amount/category shortcuts; date and time; all payment methods; masked account; reference; tags; receipt; recurring flag; essential flag; purchase-regret rating. Edit, duplicate, delete, search, filter, and sort.
- Live confirmed totals; all days of monthly bars; selectable daily category chart and transaction drilldown; monthly donut, cumulative line, budget progress, cash flow, previous-month comparison, and spending calendar heatmap. Projections are labelled estimates.
- Daily, weekday, weekend, monthly, per-category, and individual-month budgets. India-calendar period keys and persisted threshold delivery markers prevent repeats after edits or restarts. Above-budget alerts trigger immediately above 100%.
- 106 original Tanglish category/severity/achievement messages; Tamil and English budget styles; friendly, savage, motivational, professional, English, and silent personalities. Dynamic amounts and randomized variations avoid the five most recent choices.
- SMS parser for Indian money formats, bank/account/reference/merchant/date/method extraction and confidence. Salary, refunds, transfers, withdrawals, card repayments, OTPs, failures, and pending payments are distinguished. Native Android history reading in explicitly enabled builds; permission denial falls back to paste/share. Native text sharing on Android; iOS URL/Shortcuts intake and manual paste.
- Optional Gmail OAuth authorization and configurable search/sender filters; local MIME parsing; 7/30/90-day scans, opening-app scans, and OS-permitted periodic work. No Gmail passwords, raw-body persistence, or external AI processing.
- Pending/review-later/rejected screens, bulk decisions, editing before approval, restored rejections, confidence/source details, exact cross-source merging, and explicit review of uncertain duplicates. Notification actions open review when an app lock is enabled.
- Google Sheets creation/selection/opening, all six requested tabs, offline persistent queue, ID-based row upserts, retry after lost acknowledgements, tombstones, last-sync/error status, restoration, and conflict review for external edits. Receipt contents stay local.
- Savings goals and real contributions, completion celebration, subscriptions/renewals, active/paused/cancelled states, repeated-merchant suggestions, monthly/annual recurring cost, and predictions that avoid counting recurring payments twice.
- Optional challenges, budget streak, badges, transparent discipline score, no-spend calendar, merchant memory, daily advice, affordability checker, and 24-hour purchase cooldown.
- Daily/weekly/monthly reports with income, spending, categories, largest transaction, common merchant, essentials, budgets, savings rate, and previous periods. PDF/CSV export; JSON backup/restore. Configurable report reminders and best-effort calculated background summaries.
- Mobile encrypted record/receipt payloads: Android AES-GCM keys in Android Keystore; iOS AES-GCM with a device-only Keychain key. Optional biometric/PIN lock, PIN retry delay, hidden notification content, local deletion and separately confirmed cloud transaction deletion.
- Android home widget with expense/remaining amounts and Add Expense shortcut. Amounts are hidden unless explicitly enabled.

## Run and validate

Use the Flutter SDK compatible with `pubspec.lock` (Dart 3.13+). Install Android SDK platform 37, JDK 17, and the Android build tools requested by Flutter. The native device bridge is a local plugin in `packages/selavu_device` and is registered in background engines as well as the main engine.

```sh
flutter pub get
flutter analyze
dart format --output=none --set-exit-if-changed lib test packages/selavu_device/lib
flutter test
# With an attached mobile device, verify the native cipher as well:
flutter test integration_test/device_test.dart -d DEVICE_ID
flutter run
flutter build apk --debug
```

The debug APK is `build/app/outputs/flutter-apk/app-debug.apk`.

## Google Cloud and OAuth setup

**Simpler Sheets option:** use the downloadable template and Apps Script connector under [`outputs/sheets-sync/`](outputs/sheets-sync/). Follow [SETUP.md](outputs/sheets-sync/SETUP.md), deploy the script in your own Google account, then use **Settings → Google account & Sheets sync → Connect Sheets web app** with the `/exec` URL and private sync key. This needs no OAuth client ID in the Android app. The OAuth setup below remains available and is still required for Gmail import.

1. Create a Google Cloud project and enable **Google Sheets API** and, optionally, **Gmail API**.
2. Configure the OAuth consent screen, privacy-policy URL, support address, and test users. Request only the scopes used: `https://www.googleapis.com/auth/spreadsheets` and optional `https://www.googleapis.com/auth/gmail.readonly`. Public Gmail access can require Google's restricted-scope verification and any applicable assessment.
3. Create an Android OAuth client for the current application ID `com.example.my_expense_tracker` and the signing certificate SHA-1. Obtain fingerprints with `cd android && ./gradlew signingReport`. Register the production signing fingerprint separately.
4. Create a Web OAuth client for the server client ID used by Google Sign-In. This **public client ID** can be supplied with:

   ```sh
   flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID.apps.googleusercontent.com
   ```

5. For iOS, register its actual bundle ID in a separate OAuth client. Set `GOOGLE_IOS_CLIENT_ID` using `--dart-define` and add the corresponding reversed client-ID URL scheme in `ios/Runner/Info.plist`, preserving the `selavu` URL scheme.
6. Open Settings → Google account & Sheets sync. Authorize Sheets first, and authorize Gmail only if you want scanning. Create a sheet or enter the ID/URL of a spreadsheet that account can edit.
7. Use synthetic transactions to test create/edit/delete/retry/restore and external edits before relying on a live financial ledger. Only confirmed records are uploaded. Rejected and unapproved detections stay local.

Access tokens are stored with Flutter Secure Storage; refresh authorization is managed by the platform Google SDK. Background access can expire and cannot prompt interactively; reconnect in the foreground when requested. No client secret, service-account key, or private signing key belongs in Dart source or assets.

### Google setup troubleshooting

The 1.1.0+7 APK was built without `GOOGLE_SERVER_CLIENT_ID`; it cannot connect to Google until a configured build is provided. This project does not include a `google-services.json` fallback. Create the Web OAuth client in your own Google Cloud project, enable Sheets API (and Gmail API if needed), and register an Android OAuth client for `com.example.my_expense_tracker` with release SHA-1 `9F:F0:1B:40:01:EF:69:9C:DC:31:9F:37:C7:F1:45:6D:75:FF:3F:CC`. If the consent screen is in testing, add your Google email as a test user.

Build with `ORG_GRADLE_PROJECT_enableSms=true flutter build apk --release --target=lib/main.dart --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID.apps.googleusercontent.com`. The Web client ID is public configuration; never provide a client secret. Connect Google in Settings, then create/select a spreadsheet, then synchronize. Local manual tracking, receipt scanning, SMS and budget alerts do not require Sheets or Google sign-in. The setup UI now disables dependent actions until the relevant Google connection exists and shows configuration-specific errors instead of masking Google sign-in failures.

## SMS permissions and distribution

The default APK declares **no SMS permissions**. It supports manual paste and Android share-to-app. Native historical reading requires a separately enabled build and an eligible distribution configuration. Do not enable it for a Play submission without satisfying the relevant SMS permission eligibility/declaration requirements.

For an explicitly authorized sideload build:

```sh
ORG_GRADLE_PROJECT_enableSms=true flutter build apk --release --target lib/main.dart
```

This merges `android/app/src/sms/AndroidManifest.xml`, declares READ_SMS and RECEIVE_SMS, and enables the native permission request. Open Settings → SMS & notification setup, enable both notifications and SMS detection, allow the Android prompts, then send a test notification. Incoming SMS schedules local background processing after a short inbox-write delay; a 15-minute periodic scan and scans on app opening provide recovery. Android controls background timing, and force-stopping the app prevents detection until reopening it. Historical ranges are 7/30/90 days and historical imports are silent. Detected payments remain pending until approved. Disabling detection cancels SMS background work and disables the receiver’s processing. Revoke permissions in Android app settings. Raw message bodies are processed in memory and are not saved to the ledger.

For iOS, use paste, or create an iOS Shortcut that accepts shared text, URL-encodes it, then opens `selavu://import?text=ENCODED_TEXT`. There is no iOS SMS-inbox access or bundled iOS Share Extension.

## Notifications and background execution

Notifications are opt-in. Grant permission in Settings → Notification settings. Schedules use Asia/Kolkata and inexact OS scheduling. Android reboot receivers restore pending schedules. iOS background identifiers and plugin registration are included; enable the Background Modes capability in the signed Xcode target. Periodic sync/detection is separately opt-in, approximately hourly when permitted, with exponential retry. Neither Android nor iOS guarantees exact execution time, especially after force-stop, battery restrictions, or account revocation.

Renewal reminders do not record payments. Confirm a payment manually. Confirming a recurring payment advances its next renewal date, with month-end clamping. Notification actions with an enabled biometric/PIN lock require opening and unlocking the app. Daily report reminders open reports calculated from the current ledger; calculated push summaries are best effort when the foreground/background worker executes after 9 PM.

## Data, migration, and security

`lib/core/database/app_database.dart` defines the prototype tables and additive **schema v2** migration. The active repository uses the `records(kind, id, payload)` table. Payloads, including receipts and settings, are authenticated-encrypted before database writes on Android/iOS. Table kinds and random record IDs are not encrypted; merchant-memory keys are hashes. This is record-level encryption, not whole-file SQLCipher encryption. Encryption keys are not included in exports and Android automatic app backup is disabled.

Migration is intentionally non-destructive: real prototype rows are copied into the encrypted ledger, synthetic `demo-*` rows are excluded, and original prototype tables are retained as rollback data. Settings warns if legacy plaintext rows exist. Export and verify a backup before clearing old app data. Do not treat a migrated prototype database as fully encrypted while those legacy rows remain.

A JSON export is **readable financial data** chosen by the user. Keep it private. It includes optional receipt content. PDFs and CSVs also contain readable data. Sheets receives parsed records only, with masked accounts and without receipts or raw SMS/email bodies. Losing the device encryption key can make the local ledger unrecoverable; keep a verified user-controlled backup. An app PIN locks access and is salted/stretched in secure storage; database encryption uses a separate device key.

Local deletion does not delete the Google Sheet. Cloud transaction deletion has two separate confirmations and clears only Transactions rows; the other tabs remain in the user's sheet. Unlinking Google revokes access and removes the locally held access token.

## Release preparation

Choose and register your own final Android application ID and iOS bundle ID before distribution. Android vector launcher and notification artwork is included; replace the default iOS icons with approved release artwork. Create a private keystore locally, copy `android/key.properties.example` to `android/key.properties`, and fill its values. Keep both outside version control. A release fails explicitly when signing is not configured; it never silently uses debug signing.

```sh
flutter build apk --release --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID
flutter build appbundle --release --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID
```

On macOS, configure Xcode signing, the OAuth callback scheme, photo/Face ID permissions, and Background Modes, then run `flutter build ipa --release`. This Linux workspace cannot compile or validate iOS.

## Test coverage and remaining acceptance work

Automated tests cover money arithmetic, period/year/leap boundaries, budgets and repeated threshold suppression, parsing fixtures, email MIME decoding, approval/rejection, cross-source duplicate handling, masking and merchant memory, deletion, backup structure, recurring projections, offline retries, lost sync acknowledgements, conflict resolution, restoration, and navigation/manual-entry widgets. Google HTTP behavior is tested using a synthetic adapter; no live Google account is used.

Before production release, complete real-device acceptance tests for OAuth consent/revocation, native SMS permission denial/import, Keystore/Keychain encryption and process death, biometrics, notification actions/reboot, home widgets, background scheduling, TalkBack/VoiceOver, large text, and actual PDF sharing. iOS requires a macOS/Xcode build. The application interface and reports are English. Notification language is configured separately and uses Roman script. Sheets row IDs make retries idempotent for this client, but Sheets offers no transactional compare-and-swap across independent devices: review detected conflicts and avoid simultaneous first writes from several devices.

See `PRIVACY_POLICY_TEMPLATE.md` and replace its publication details before release.


## UI redesign preview and release gate

The redesigned home contains the selected day's category donut, monthly budget/spending bars, and a persistent full-width **Add Expense** action. Manual quick entry opens a modal sheet. The four destinations are Home, History, Budgets, and Settings. History owns approval review; Settings links to integrations, preferences, categories, and advanced tools. The Manrope variable font is bundled under its SIL Open Font License in `assets/fonts`.

The app identifiers, SQLite filename, encryption key aliases, OAuth settings, native channel names, and existing records are preserved. Internal `selavu` identifiers are retained deliberately for compatibility. Visible branding is **My Expense Tracker**.

Actual Android emulator screenshots are in `artifacts/ui-preview`. They are captured from the app's rendered emulator surface by Flutter's integration-test screenshot API. The preview test uses an isolated in-memory demo database, without touching real local records or connected accounts.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test integration_test test_driver
flutter analyze
flutter test
flutter emulators
flutter devices
flutter emulators --launch SmartCalorie_Phone
flutter drive --no-pub --driver=test_driver/redesign_driver.dart --target=integration_test/redesign_preview_test.dart -d emulator-5554
flutter test integration_test/device_test.dart -d emulator-5554
```

The preview exercises chart drilldown, month selection, adding/editing/deleting a transaction, approving/rejecting detections, editing a budget, and dark mode. Its demo data is compiled only into the explicit integration-test target. `lib/main.dart` keeps the empty real mobile ledger; the demo onboarding option is disabled in release mode.

**The UI design has been approved.** The additional monthly category donut is implemented on History, the second tab. Release APK creation requires the private keystore and `android/key.properties` to be configured locally using `android/key.properties.example`. A local release key has been generated at `android/keystore/my-expense-tracker-release.keystore`, with passwords in `android/key.properties`. Both are private and excluded from Git. Back them up securely and retain the same key for future updates. Real Google API verification still requires configured OAuth clients and a consenting account; the UI redesign does not change those integrations or claim live Google validation.

Latest redesign verification: 51 unit/widget tests passed; the full emulator UI workflow passed, including category drilldown, exact daily amounts, month switching, add/edit/delete, approval/rejection, budget editing, and dark mode; two native Android encryption/approval tests passed. Static analysis and formatting checks passed. Captures are from an Android 16 / API 36 emulator at 1080 × 2400. A signed production APK has been built at `build/app/outputs/flutter-apk/app-release.apk` from `lib/main.dart`. Release signing is configured locally; the demo onboarding action is disabled in release mode.


The History tab now opens with a monthly category donut matching the daily donut's presentation: centered total, pastel category slices, category amounts, a month/year picker, and category drill-down scoped to that month. Both charts share `CategorySpendingCard`. Pending/rejected/deleted entries, income, transfers, and investments do not inflate the monthly total; linked refunds reduce consumption. Existing history search, filters, approvals, editing, and deletion remain available below the chart.


For an interactive isolated emulator demo, run `flutter run --target=lib/preview.dart -d emulator-5556`. This entry point uses an in-memory database and is explicitly disabled in release mode. Production builds continue to use `lib/main.dart`.


Release verification: APK signature verified against the new local release key; Android reports it as non-debuggable with the My Expense Tracker label; restricted SMS permissions are absent in the standard build. The signed APK installed and launched successfully on the isolated Android emulator. Back up the private keystore and `android/key.properties` securely; the same signing identity is required for future updates.

### SMS and notification update — 1.0.1+2

The personal SMS-enabled release is `build/app/outputs/flutter-apk/app-sms-release.apk`. It uses the existing release signing identity: install it over the existing app without uninstalling to preserve local records. Existing users are offered permission setup after updating. The release resource shrinker explicitly retains the notification icon, which is referenced by name by the notification plugin. Deterministic SMS inbox IDs prevent repeated alerts and re-importing rejected entries.

SMS-fix verification: 57 unit/widget tests passed and static analysis reported no issues. The signed release was exercised on the Android emulator: both real Android permission dialogs appeared, the setup test alert was posted, and a synthetic incoming bank SMS triggered a successful background worker and a transaction alert while the app was on the launcher. The parsed ₹350.50 SWIGGY payment appeared in Pending approvals while confirmed spending remained ₹0. Foreground refresh keeps its last snapshot visible; settings updates merge with the persisted record so a stale background scan preserves newer permission choices. Captures are in `artifacts/sms-fix/`.

### Alert behavior — 1.0.2+3

Automatic SMS/email detections display merchant and amount with Approve and Discard actions. Manual entries, pasted/shared text, and historical SMS imports do not generate detection alerts. Confirmed spending can still trigger a budget threshold warning. The privacy switch now hides details on the Android lock screen while preserving useful text in unlocked notifications. Budget alerts use a high-importance channel and randomized Tanglish copy by default (language/personality preferences remain respected); crossed thresholds are remembered per period. When one payment crosses several thresholds, only the highest newly reached warning is posted. Notification actions reload the ledger before looking up a transaction created by a background worker. All 60 unit/widget tests pass.

### Alert and review update — 1.0.3+4

Every newly confirmed expense above the daily limit triggers another varied Tanglish warning. Per-expense markers avoid duplicate alerts from refreshes; edits and deletes do not count as additions. Budget messages have no daily/category prefix. Detection alerts use plain English, show the amount, and offer Add or Reject. Add opens the review form and requires an explicit category choice before confirming; approval rows and bulk review use the same review form. Dark mode uses navy surfaces and blue accents. Install the signed SMS-enabled APK over the existing app to preserve the ledger.

### Notification-only approval — 1.0.4+5

Expand a detected-payment notification to see Food, Snack, Groceries, Investment, Others, and Reject. Tapping a category confirms the payment directly in the background without launching an activity. Investment remains excluded from spending. The native expanded layout keeps all five categories visible instead of relying on Android smart-reply suggestions, which can truncate choices. The notification plugin’s non-exported action receiver launches the registered Dart callback; it validates category choices, reloads and updates the encrypted ledger transactionally, ignores repeated actions, and refreshes the foreground ledger when present. Duplicate/refund validation still applies; a failed action leaves the payment pending with retry controls. Budget notifications now contain only the randomized core message, with no appended advice or amount summary. All 65 unit/widget tests pass; static analysis is clean.

Final Android acceptance check: the expanded notification visibly showed all five categories plus Reject. After the background app process was killed, tapping Investment dismissed the payment notification while the Android launcher remained the resumed activity. Screenshots are in `artifacts/v1.0.4/`. The final APK signature matches the existing release key and declares the expected SMS permissions.

### Debit detection and budget routing — 1.0.5+6

The SMS parser handles debit/credit amounts with currency punctuation (Rs:, INR.), currency after the number, Dr/Cr abbreviations, and bare amounts next to debit/credit wording. Debit variants include sent, deducted, and charged. Amount selection skips labelled balance amounts; appended never-share-OTP warnings do not suppress completed transactions. A credit-only or malformed custom amount rule falls back to the standard parser for other formats. Detected debits remain pending expenses and credits remain pending income. Budget notifications explicitly target the main dashboard; old alerts with no payload also open the dashboard. Transaction, report, and renewal notifications retain their appropriate destinations.

Exact supplied-format regression coverage uses masked Canara `Acct ... Dr. INR 1.00 ... UPI:` and multiline HDFC `Sent Rs.1.00` examples. Both detect a pending expense for ₹1.00; the Canara balance is ignored and UPI references and two-digit dates are parsed. A unique Home-navigation token resets a previously selected History tab for every limit-alert tap. All 85 tests pass; static analysis is clean.

Final signed Android acceptance checks passed: a Canara-style Dr debit created a detection notification; approval triggered the daily-limit alert, whose tap opened the dashboard rather than approvals. Both a multiline HDFC Sent debit and an HDFC Cr credit posted detection notifications while the app remained on the launcher.


## Additional features — 1.1.0+7

Existing functionality is retained. Home still contains only today's spending donut, the current month's chart and Add Expense. The four navigation tabs remain Home, History, Budgets and Settings. The existing blue dark theme is kept.

| Area | Added or extended |
| --- | --- |
| Budgets | Smart daily recommendation, adaptive limit toggle, essential/future bill and recurring-payment reservations, exhaustion warning, purchase before/after comparison |
| History | Calendar/list selector, historical daily limits, recorded/no-record/no-spend distinctions, category drill-down, date-specific entry, under-budget streaks, split bills and borrowed/lent money |
| Receipts | Camera/gallery, preview, edge crop and rotate, bundled on-device Android ML Kit OCR, native iOS Vision implementation, uncertain-field review, total/tax/date/merchant/reference extraction, duplicate checks, explicit confirmation |
| Recurring expenses | Weekly/monthly/quarterly/half-yearly/yearly/custom dates, start/end, categories, methods, essential flag, four reminder lead times, pause/complete/cancel, EMI installments, confirmed-payment matching and repeated-merchant suggestions |
| Wishlist | Product details/link/private image, priority, 24/48/72-hour/7-day/custom cooldown, countdown, purchase confirmation, skip/extend/still-wanted actions, monthly avoided-spending statistics and affordability integration |
| Splits | Equal/weighted/percentage/custom shares, separate personal expense and cash paid, contacts, borrowed/lent balances, partial/full settlements, editable native share reminders, safe split editing and deletion |
| Notifications | Individual daily/monthly/subscription/EMI/cooldown/settlement/smart-budget toggles; Tamil, Tanglish and English copy; opt-in daily Android smart-budget work with retry deduplication |

### Data compatibility and synchronization

The existing Drift schema and encrypted `records` repository are reused. An idempotent feature-data migration copies legacy cooldowns into Wishlist while keeping the old data. Historical daily budgets and new records are stored with stable IDs and created/updated timestamps. JSON backup restoration understands new record kinds and recurrence frequencies; SQL migration tests preserve original prototype expenses.

Sheets adds missing tabs for Split Expenses, Settlements, Contacts, Wishlist, Avoided Spending, Daily Budget History, No Spend Days and Recurring Payments. Existing Transactions, Budgets, Categories and Recurring Expenses tabs are reused. New-tab synchronization uses stable row IDs, retry-safe upserts, deletion tombstones and explicit conflict review; unknown spreadsheet tabs are kept. Offline edits remain queued. Receipt tax is included in confirmed transaction metadata; receipt/product image bytes are not uploaded to Sheets. There is no new backend, paid AI API, microphone permission or voice dependency.

Receipt images use the existing private encrypted local record storage. OCR text is transient. Android's bundled Latin-script recognizer works offline; unsupported scripts or unclear fields require manual correction. The iOS Vision implementation needs macOS/Xcode and physical-device acceptance testing. Live Google OAuth/Sheets was not exercised against a personal account in this isolated preview; retry, conflict and multi-device restoration behavior is tested with a simulated Sheets server.

### Preview and review

Actual screenshots: [open the eleven-screen gallery](artifacts/feature-preview/index.html). Screenshot PNGs are in `artifacts/feature-preview/`.

The preview uses `lib/preview.dart`, guarded against release mode, an in-memory demo ledger and the separate Android application ID suffix `.preview`; it does not replace the production app or import user data. The synthetic receipt fixture exists only under `integration_test/`.

```sh
flutter pub get
dart format lib test integration_test test_driver
flutter analyze
flutter test
ORG_GRADLE_PROJECT_enableSms=true flutter run --debug -t lib/preview.dart -d emulator-5556
ORG_GRADLE_PROJECT_enableSms=true flutter drive --driver=test_driver/features_driver.dart --target=integration_test/additional_features_test.dart -d emulator-5556
```

The on-device walkthrough checks every requested screen, actual offline OCR extraction and receipt approval, navigation, Home's minimal layout and dark mode. Unit/widget tests also cover financial calculations, camera denial, crop/rotate, migration, backup, recurrence, EMI matching, splits/settlements, notification configuration and synchronization. Per the supplied specification: **Do not generate the final release APK until the emulator UI is approved.** The feature work is being delivered as a debug preview for that review.

Final feature verification: **126 unit/widget tests passed**, `flutter analyze` reported no issues, formatting completed, and `git diff --check` passed. The Android emulator integration walkthrough passed and produced all eleven screenshots above. Receipt OCR was exercised with airplane mode enabled, including total and tax extraction and explicit approval before saving. No new release APK was generated for this feature update. Live personal-account Google synchronization and iOS device acceptance remain unverified as described above.

### Approved release

The user explicitly approved the emulator UI and authorized the release build. Version **1.1.0+7** was built from `lib/main.dart` with `ORG_GRADLE_PROJECT_enableSms=true flutter build apk --release --target=lib/main.dart`. The signed APK is at `build/app/outputs/flutter-apk/app-sms-release.apk` (also `app-release.apk`); its SHA-256 checksum is in `app-sms-release.apk.sha256`. Its signing certificate matches the previous release, and its manifest includes READ_SMS and RECEIVE_SMS. Install over the existing app without uninstalling to retain local data. The debug preview remains separate and production cannot enable the isolated demo seed.

Final release analysis is clean and all 126 tests passed after repairing the SMS parser's missing compatibility methods. The earlier review-pending notes above document the preview stage; the release is now authorized and generated. Live Google account synchronization and iOS device acceptance remain unverified.

The signed APK installed successfully as an in-place update on the isolated Android emulator and launched with Android reporting `Status: ok`.

### Template and Apps Script connector — 1.1.1+8

The app accepts a deployed Google Apps Script web app URL and private sync key as an alternative Sheets transport. It reuses the existing transaction/supporting-record synchronization, offline queue, retry handling, deletion markers and conflict review. Foreground and optional background sync recognize either connection. Gmail continues to use OAuth separately.

The deliverables are [My-Expense-Tracker-Template.xlsx](outputs/sheets-sync/My-Expense-Tracker-Template.xlsx), [Code.gs](outputs/sheets-sync/Code.gs), and [SETUP.md](outputs/sheets-sync/SETUP.md). The template includes the exact fourteen app data tabs and an import/setup guide, with no demo financial records. The script initializes missing tabs/headers while preserving existing data, authenticates each request, restricts operations to the attached spreadsheet and known schema, rejects invalid batches before writing, serializes requests with a script lock, and escapes formula-like text. Keys remain in Script Properties and Android secure storage, separate from ledger backups. A restored device must enter its key again.

Run local connector contract checks with `node tools/sheets_connector/connector.test.mjs` and app checks with `flutter test test/sheets_web_app_test.dart`. The local tests simulate the web app; actual deployment, consent and live cloud synchronization require the user's own URL. No website is created by this update; a later website needs a server-side adapter or Apps Script-hosted frontend to keep the key private and handle browser restrictions.

Verification: 133 unit/widget tests passed; final analysis reported no issues; the Android connection-form walkthrough passed, including the masked private-key field and cancellation without modifying records. The fifteen-sheet workbook was exported and visually reviewed. Connector contract tests cover authentication, RAW writes and formula-like text, idempotent retries, schema/range validation, locking, setup preservation and explicit cloud clearing. The signed 1.1.1+8 APK retains the production application ID, signing identity and SMS permissions. The delivery bundle is `outputs/sheets-sync/My-Expense-Tracker-Package.zip`.

Connector setup fix: `setupTemplate` now displays connection details with a non-blocking modeless HTML window instead of `Ui.alert`, which suspended execution until dismissed in the spreadsheet tab. Setup also reads the tab inventory once and skips repeated formatting. Existing rows and keys are preserved. Regression checks verify that setup returns without a blocking alert and does not reformat the imported tabs. Only Code.gs needs updating; the APK and workbook remain compatible.

Connector revision `2026-12-06.3` adds `diagnoseSetup` for safe editor-side setup checks and controlled error codes for missing tabs, header mismatches and spreadsheet access failures. Browser GET identifies the deployed revision without exposing records or keys. Diagnostic regression checks verify missing/incorrect headers are detected and private keys and spreadsheet IDs are absent from logs. Saving Code.gs must be followed by deploying a new version for `/exec` to use the update.

Revision `2026-12-06.4` fixes synchronization after a successful connection: Dart's URI path retains escaped reserved characters in ranges such as `Categories!A2%3AF`; the connector now decodes a range once before applying the schema allowlist. A replay of 50 requests captured from the real app service test reproduced the failure before the fix and passed afterward. Encoded quotes, spaces and colons have regression coverage, and encoded unknown sheet names remain rejected. Updating and redeploying Code.gs is sufficient; the Android APK and existing key remain compatible.


## Final application upgrade — 1.2.0+9

The app retains its existing ledger, signing identity, application ID and four primary tabs. The Home screen contains today's spending donut, calendar-month chart and Add Expense. See [final feature list and limitations](docs/FINAL_VERSION.md), [performance evidence](artifacts/final-upgrade/PERFORMANCE.md), and [Android screenshots](artifacts/final-upgrade/index.html).

New financial features include tracked accounts/wallets, owned transfers, account reconciliation, richer transaction classifications, linked partial refunds, pending refund plans, investment tracking, salary-cycle budgets, weekly category budgets, savings allocation histories, merchant rules, editable quick templates, bulk history actions, trash restoration and thirteen-card Monthly Wrapped with PDF/PNG sharing. Existing receipt OCR, SMS/Gmail review, split bills, contact settlements, recurring/EMI, wishlist and backups are retained.

Notifications use a local catalog of 2,035 templates (407 per language), five Roman-script languages and Random Mix, independent tones, quiet hours, safe placeholders and configurable approval categories. Regional language quality still requires native-speaker review. Notification settings never translate the app interface.

The Sheets schema has twenty data tabs. Existing users must update and redeploy Code.gs using the [upgrade instructions](outputs/sheets-sync/SETUP.md); do not replace an existing sheet with the blank template. The connector version is 2026-12-07.1. Transactions remain authoritative; separate feature tabs hold supporting records. Notification preference backup is opt in.

Final automated checks: 153 unit/widget tests, connector contract tests, Android integration screens and synthetic 1k/10k/50k measurements. Debug emulator measurements are not physical-device release benchmarks. Live Google/Gmail authorization, quotas and sync require the user's deployed configuration. Regional templates are explicitly flagged for native-speaker review. The production target is lib/main.dart; synthetic ledgers run only through integration-test targets.

Final downloads: [signed APK](outputs/final-upgrade/My-Expense-Tracker-1.2.0.apk) and [complete package](outputs/final-upgrade/My-Expense-Tracker-Final-Package.zip). Signature, SMS permissions, non-debuggable flag and checksums are verified. The release installs with adb install -r over the previous emulator application and launches successfully.


## Funny spending dialogues — 1.2.1+10

Spending alerts now select directly from 50 complete funny dialogues in each of English, Romanized Tamil, Kannada, Hindi and Telugu (250 new lines). They do not translate an English message at runtime or wrap a dialogue with an event prefix, advice suffix, amount summary or emoji. The app name remains the notification title. Payment reminders and transaction approvals retain their required details.

Daily, monthly and category spending alerts share each language's dialogue pool. Recent dialogue IDs are saved per language; the last 49 selections are excluded from the 50-line pool, including after reopening the app. Random Mix selects from the chosen language's own stored text. Preview and Send Test Notification also advance the selection. These spending alerts use funny copy regardless of the general personality setting; that setting continues to control other notification events. Regional text remains flagged for native-speaker review.

Catalog total: 2,285 templates, including 50 standalone spending dialogues per language. The original integration-test performance results under artifacts/final-upgrade remain measurements of 1.2.0, not new 1.2.1 benchmarks.

Notification update downloads: [signed 1.2.1 APK](outputs/notification-update/My-Expense-Tracker-1.2.1.apk) and [update package with all dialogues and checksums](outputs/notification-update/My-Expense-Tracker-Notification-Update.zip). Validation: 157 unit/widget tests, clean analysis, ten real Android notification bodies verified, matching release signature and successful emulator upgrade installation/launch. No Sheets connector change is needed for 1.2.1.


## Soft Lavender — 1.3.0+11

The shared Material theme uses the requested Soft Lavender background/surface/primary/text/chart/progress palette, with a matching dark lavender variant. Theme preferences are retained. Charts, native approval text, Android widgets, launcher and launch backgrounds use the refreshed colours. Distinct muted category and budget-status colours remain available.

Spending Analytics now has four aligned overview metrics, consistent card padding and section gaps, separate dated chart sections, a seven-column calendar, and expandable details for the remaining metrics and comparisons. Legends wrap on narrow screens and with large text. Chart/category/date drilldowns and planning/report links remain available. Calendar-month charts are distinguished from active salary-cycle budgets.

Notifications add one contextual emoji by default when no emoji preference has been saved. An explicitly disabled emoji preference is preserved. The Roman-script validator permits a small approved emoji set, and notification preview, immediate alerts and scheduled reminders use the same preference. Existing funny dialogue rotation remains intact.

Validation: 164 unit/widget tests pass; static analysis is clean; analytics is exercised at 320/390/800 logical pixels, doubled text size and dark mode. The Android walkthrough captures twelve actual screens in [the gallery](artifacts/soft-lavender/index.html). Ten actual Android notification bodies with emojis were verified across all five languages. Test ledgers are isolated and synthetic; the production target remains lib/main.dart. No ledger schema, account, transaction or spreadsheet changes are needed for this visual update.

Soft Lavender downloads: [signed 1.3.0 APK](outputs/soft-lavender/My-Expense-Tracker-1.3.0.apk), [complete update package](outputs/soft-lavender/My-Expense-Tracker-Soft-Lavender.zip), and [screenshots](artifacts/soft-lavender/index.html). Release signature/permissions verified; in-place emulator installation and startup passed.


## Emerald appearance — 1.4.0+12

Settings → Appearance now offers **Light Mode — Modern Emerald** and **Dark Mode — Midnight Emerald**. Selection applies immediately throughout the existing app and persists in encrypted local settings. New/unset theme preferences default to Light Mode, even when the device uses dark mode. Saved Dark choices and legacy System choices remain compatible.

All palette values are centralized in the FinanceColors theme extension in lib/core/theme/app_theme.dart. Charts resolve the active palette; income, expense, warning, border, form, dialog and navigation colours follow the selected theme. Native Android counterparts are centralized in packages/selavu_device/android/src/main/res/values/finance_colors.xml; widgets use the saved app theme. Manrope, existing screen structures, rounded cards and minimal shadows are retained.

No financial data, ledger schema, budget rules, notification behaviour or Sheets connector changes are required. Appearance tests check both exact palettes, normal-text contrast, instant switching without recreating the application state, saved-theme persistence after closing/reopening the database, and unchanged transaction contents.

Emerald downloads: [signed 1.4.0 APK](outputs/emerald-themes/My-Expense-Tracker-1.4.0.apk), [update package](outputs/emerald-themes/My-Expense-Tracker-Emerald.zip), and [theme gallery](artifacts/emerald-themes/index.html). Final validation: 167 tests passed, clean static analysis, Android switching walkthrough passed, existing signing certificate preserved.


## Readability release — 1.4.1+13

The approved text-readability changes are available in [the signed APK](outputs/readability-update/My-Expense-Tracker-1.4.1.apk). Descriptions and paragraph text have stronger contrast and more readable sizing/line spacing. Dates/chart labels are clearer; selected Appearance labels use neutral readable text while selection icons remain emerald. Theme text styles resolve consistently during refresh and transitions.

The release build, version, signing certificate, non-debuggable flag, SMS permissions and SHA-256 checksum were verified. Unit tests and release installation checks were not rerun for this build, following the user's request. The changes were reviewed in the running debug app before building. Install over the existing app; no spreadsheet or data migration is required.
