# My Expense Tracker 1.2.0

The existing Flutter application is upgraded in place. Install over the current app to preserve local records; do not uninstall first. Keep a verified local backup before updating.

## Included features

- Four English navigation tabs; INR amounts, India dates, light and blue dark themes; Home retains only two spending charts and Add Expense.
- Manual expenses, receipt camera/gallery with offline OCR and review, pasted transaction alerts and editable quick templates. Search, filters, edit, duplicate, delete, recent trash restoration, bulk category/nature edits and selected CSV export.
- Approval-based SMS and optional Gmail detections, debit/credit parsing, salary/refund/cashback/investment/loan distinctions, duplicate safeguards and configurable notification category approval. Locked approval actions require app authentication. Manual entry does not generate a detection notification.
- Authoritative transaction types: expense, income, refund, cashback, transfer, investment, redemption, loan disbursement/repayment, borrowed, lent, settlement and adjustment. Ambiguous credits stay pending for classification. Income, personal consumption and cash movement are calculated separately.
- Tracked bank, cash, credit-card, wallet and investment accounts with masked identifiers, opening dates/balances, archive, credit limits, owned transfers and reconciliation. Balances are recorded balances rather than live bank balances.
- Linked full/partial/multiple refunds with over-refund validation, pending/cancelled refund plans and reminders. Refund cash flow follows its actual date. Investment contributions are separate from consumption and can optionally count toward cash-outflow budgets.
- Daily, cycle/monthly and category limits; salary cycle days 1–31 with month-end clamping; weekly category budgets; adaptive daily allowance with reserved recurring payments. Configurable thresholds, grouping, cooldown and repeated per-expense alerts after the daily limit.
- Savings goals with target/date/priority/account/status/reminders, private image, signed contribution/withdrawal histories, weekly/monthly needs and history-based completion estimates. Actual linked contributions and virtual allocations are distinguished; source transactions cannot be allocated twice.
- Existing subscriptions/EMIs and custom recurrence, due reminders, payment matching, confirmation before recording; splits and personal-share/cash separation; contacts, lent/borrowed money, due dates and partial settlements.
- Purchase affordability, wishlist cooldowns and avoided-spending statistics. Unused budgets and skipped purchases are not treated as actual savings.
- Local daily/week/month comparisons, category/merchant patterns, recorded-day weekend comparisons, sample-gated unusual-purchase flags and projections. Thirteen-card Monthly Wrapped with archive selection, privacy switch and explicit PDF/PNG sharing.
- Financial reports with daily/week/month/year/salary/custom dates, category/type/account filters and amount hiding. Cash-flow totals are explicitly labeled as all transactions in the selected period. PDF/CSV exports and selected-history CSV are user initiated.
- 2,035 bundled notification templates across English, Romanized Tamil/Kannada/Hindi/Telugu; Random Mix; independent Friendly/Funny/Savage/Motivational/Professional tones; silent mode, emoji toggle, quiet hours, per-event settings, preview/test, Roman-script validation, safe dynamic fallbacks and recent-message history. Regional templates require native-speaker review.
- User-owned Sheets via OAuth or supplied Apps Script connector, twenty data tabs, stable IDs, tombstones, conflict reporting, persistent queue, batched writes, retry/backoff and safe opt-in notification preference backup. Local record audit history, backup/restore, receipt encryption, PIN/biometrics, widget privacy and adaptive widget sizes remain available.

## Installation and spreadsheet upgrade

Install the signed release APK over the existing application. Open Settings to verify permissions and preferred notification language/personality. Android may retain previous notification-channel preferences; check the system channel settings if an alert is silent.

For an existing spreadsheet, replace its Apps Script with the packaged Code.gs, run setupTemplate to add missing tabs, then update the existing deployment to a new version. Keep the spreadsheet, existing rows, URL and key. New users can import the blank workbook. Follow SETUP.md in the package.

## Validation and remaining limits

Automated financial, migration, backup, parsing, notification, privacy, sync and widget tests pass. Android integration covers nine screenshots and synthetic 1k/10k/50k ledgers. See PERFORMANCE.md for actual results and measurement scope.

Live Google OAuth/Gmail authorization and the user's deployed Apps Script were not tested in this upgrade because no deployment credentials were supplied. Gmail requires a configured OAuth client and Google's consent setup; the template connector works independently of that setup. No real bank access is implemented.

SMS formats vary, so review detections before confirming. Android controls notification actions, permissions, background timing and launcher widget sizing; physical-device reboot, battery restrictions and accessibility acceptance remain deployment checks. Regional notification templates are machine-authored and flagged for native-speaker review rather than linguistically certified.

Large-data results use debug emulator/in-memory records; host sync timings use a zero-latency synthetic transport. They do not measure encrypted disk cold start, physical-device battery, real network latency or Google quotas. No performance claim beyond those measurements is made.

Google Sheets is not transactionally atomic across independent devices. Review reported conflicts and avoid concurrent first writes. Spreadsheet contents rely on Google security/sharing and are not application-level end-to-end encrypted. Receipt/product images and secrets are excluded from Sheets.

iOS compilation and acceptance were not performed in this Linux environment. The Android application identifier and signing identity are preserved; store publication and OAuth verification are separate tasks.
