# My Expense Tracker 1.2.1 — funny spending notifications

Install My-Expense-Tracker-1.2.1.apk over the existing app without uninstalling. The application ID and signing identity are preserved. This update does not require a spreadsheet or Apps Script change.

- Fifty complete funny spending dialogues in each of English, Romanized Tamil, Kannada, Hindi and Telugu: 250 new lines, stored directly in local assets.
- Spending alerts choose a line from the selected language, with no runtime translation and no added event prefix, advice suffix, amount summary or emoji. The notification title is the app name.
- Daily, monthly and category alerts share a language pool. The last 49 unique selections are excluded from the 50-line pool. Recent IDs persist across app restarts; Random Mix keeps separate language histories.
- Preview and Send Test Notification advance the dialogue instead of reusing the displayed line indefinitely.
- Budget thresholds, per-expense overspending notifications, permissions, quiet hours, lock-screen privacy and Home routing are retained. Transaction approval and payment reminder details remain available.
- Spending alerts always use funny copy as requested; the general personality setting continues to apply to other events.

The included DIALOGUES.json lists the 250 exact standalone lines for review. Regional language text is flagged as requiring native-speaker review. Android's own app header is separate from the dialogue body.

Validation: 157 unit/widget tests pass; static analysis reports no issues. Rotation tests cover all five languages, 125 selections per language, mixed budget events, Random Mix, saved-settings round trips, 55 real service calls with a ledger reload, and repeated Preview/Test button taps.

Android integration also passed: ten actual notifications, two distinct exact authored bodies in each language. These use an isolated preview ledger and the real Android notification service. Results are included in android-results.json.

Release verification: existing signing certificate and application ID preserved; non-debuggable; SMS enabled; microphone permission absent; all 250 dialogue texts verified inside the compiled APK. In-place installation and launch passed on the emulator.
