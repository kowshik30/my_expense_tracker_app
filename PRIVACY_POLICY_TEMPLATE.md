# Privacy Policy Template — My Expense Tracker

Controller: [Name]  
Contact: [Email]  
Effective date: [Date]  
Jurisdiction: [Jurisdiction]

Replace bracketed details and have the release policy reviewed for your actual distribution and practices before publication.

My Expense Tracker uses a local SQLite ledger. On supported Android and iOS installations, new financial record payloads and attached receipts are encrypted using device-protected keys. Upgrades from the original prototype retain its old plaintext tables as rollback data, show a warning, and require a verified backup before old app data is cleared. Desktop demo data is synthetic and temporary.

The app does not request bank passwords, OTPs, card PINs, CVVs, or full account/card numbers. It masks account identifiers to the last four characters. Users should not put sensitive credentials into free-text descriptions or tags.

SMS access is optional and limited to explicitly enabled, eligible Android builds. Selected transaction messages are processed locally to produce pending detections. Gmail access requires separate Google OAuth permission and uses configurable transaction search filters. The app does not ask for Gmail passwords. Raw SMS messages and email bodies are not saved to the ledger, uploaded to Sheets, or sent to AI services.

Detected transactions require approval before affecting confirmed expenses. Users can reject detections, revoke device SMS permission, disable scans, and disconnect Google. Disconnection revokes the application's Google authorization and removes its stored access token. OAuth access tokens and app PIN verification data use secure device storage.

Only after the user connects Google and selects a sheet are confirmed expenses and supporting budget/category/goal/subscription records sent directly to the user's Google Sheet. Google processes that data under its own terms and privacy policy. Local receipts are not uploaded. No paid backend, advertising SDK, or developer-operated financial-data service is used by this implementation.

Notification content can be hidden. Android widget amounts are hidden unless the user enables them. Biometric verification uses the operating system; the app does not receive biometric templates. Background execution is optional and subject to operating-system restrictions.

Users may export reports or readable JSON backups through the platform share sheet. These exports contain private financial information and possibly receipt images; the user chooses their destination and is responsible for protecting them. Local deletion does not delete cloud data. Clearing cloud transaction rows requires separate confirmations; users can delete the entire spreadsheet directly through their Google account.

Data is retained locally until the user deletes it or removes app data. The user's Google Sheet remains under their account's retention settings. Contact [Email] with privacy questions. Publish the completed policy at a public HTTPS URL before store submission or Google API verification.

Notification language, personality and safe notification preferences are uploaded only when preference backup is enabled. Local merchant rules, masked tracked-account records, savings allocation history and other supported planning records can synchronize with the connected user-owned Sheet. App PINs, device encryption keys, OAuth tokens and the Apps Script private sync key are excluded. Google Sheets security depends on Google account and sharing controls; the app does not provide end-to-end encryption for spreadsheet contents.

Notification text is generated from bundled local Roman-script templates without external translation or AI requests. Regional templates are marked as requiring native-speaker review. Financial audit records remain in encrypted local storage and user-controlled local backups. Users choose when to export or share PDF, CSV and PNG reports; amount-hiding controls reduce the information shown but exports should still be reviewed before sharing.
