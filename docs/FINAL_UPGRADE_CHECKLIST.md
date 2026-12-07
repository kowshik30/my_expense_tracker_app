# Final upgrade implementation checklist

The existing Flutter/Riverpod application and encrypted Drift records repository are retained. Existing application ID, signing identity, SMS permission variant and user records must remain compatible. The latest user specification is the source of requirements; earlier feature delivery is not proof that newly requested functionality is present.

## Phase 1: audit

- [x] Inspect ledger, transaction model, budget calculations, navigation, entry forms, notification scheduling, Sheets transport and Apps Script schema.
- [x] Identify existing receipts, recurring/EMI, split/settlement, wishlist, backup, security and approval workflows for reuse.
- [x] Identify gaps: tracked accounts, richer classifications, cycle budgets, savings history, notification language/personality separation and catalog, analytics/wrapped, templates, bulk operations and measured performance.

## Phase 2: financial foundation

- [x] Extended transaction classifications, refunds/cashback and investment separation.
- [x] Tracked accounts, transfers, credit limits and reconciliation.
- [x] Preserve old JSON and migrate optional metadata safely.
- [x] Financial accuracy and restoration regression tests.

## Phase 3: financial planning

- [x] Salary/custom cycles and weekly category budgets.
- [x] Cycle-aware smart allowances and reserved commitments.
- [x] Savings contributions/withdrawals, allocations and history.
- [x] Planning UI and accuracy tests.

## Phase 4: notifications

- [x] English UI independent of notification language.
- [x] English, Romanized Tamil/Kannada/Hindi/Telugu and Random Mix.
- [x] Independent personalities, emoji toggle, quiet hours and preview.
- [x] At least 200 distinct templates per language with metadata and placeholder validation.
- [x] Persistent recent history and safe Roman dynamic-text fallback.
- [x] Native-speaker review status explicitly documented.

## Phase 5: analytics and experience

- [x] Local comparisons, merchant/category insights and supported projections.
- [x] Monthly Wrapped and supported privacy-aware exports.
- [x] Editable merchant rules, quick templates, trash and bulk history actions.
- [x] Widget sizes and privacy/authentication review.

## Phase 6: integration and quality

- [x] New supporting record types in both Sheets transports; preserve old data.
- [x] Backup/migration/security regression tests.
- [x] Measure 1k/10k/50k synthetic datasets; distinguish host from Android measurements.
- [x] Emulator review, accessible layouts, documentation and final feature list.
- [x] Final signing and APK verification. Release authorized by the user’s earlier explicit APK approval and instruction to complete.

Evidence: 153 unit/widget tests pass; flutter analyze reports no issues; connector contract tests pass; Android integration covers nine screenshots and 1k/10k/50k datasets; host synthetic sync measurements are recorded separately. See artifacts/final-upgrade/PERFORMANCE.md and docs/FINAL_VERSION.md.

External acceptance remains open: the user's live Google/Gmail authorization and deployment; native-speaker review; physical-device release cold-start, background/reboot, battery and accessibility checks. These are documented limitations, not passed tests. iOS was not built on Linux.

Release 1.2.0+9: certificate matches the existing release, app ID preserved, non-debuggable, READ_SMS/RECEIVE_SMS present, microphone permission absent. Final APK and package member checksums verified.
