# My Expense Tracker: your spreadsheet and web app

Use the supplied APK, `My-Expense-Tracker-Template.xlsx`, and `Code.gs` together. No Google Cloud project or OAuth client ID is required for this Sheets connector. Your spreadsheet stays in your own Google account.

## Updating an existing connected spreadsheet

For the minimal four-page layout, use `../simple-sheets/Code.gs` and follow `../simple-sheets/SETUP.md`. Run `simplifyWorkbook` on your existing spreadsheet to add Daily Spend, Monthly Chart, Liabilities and Investments and hide the technical tabs without deleting sync data. Do not import the blank workbook over existing records.

Keep your current spreadsheet and existing records. Replace its Apps Script Code.gs with the new supplied file, run setupTemplate once to add the six new supporting tabs, then choose Deploy → Manage deployments → Edit → New version → Deploy. Existing sheet rows and the private key are preserved. Keep the same /exec URL and key in the app. Do not import a blank workbook over your existing data. Synchronize now, then verify the existing transaction count and one new account/template record.

## 1. Import your template (new users only)

Upload `My-Expense-Tracker-Template.xlsx` to Google Drive. Open it with Google Sheets and choose **File → Save as Google Sheets**. Work with the new Google Sheets copy, not the original Excel file. Keep sharing set to **Restricted**.

The workbook contains the app's twenty data tabs and a Start Here guide. It starts with no sample expenses. The app fills the data tabs during synchronization.

## 2. Add and authorize the connector

In that Google Sheet, choose **Extensions → Apps Script**. Replace the editor's Code.gs contents with the supplied `Code.gs`, then save.

Select **setupTemplate** from the function dropdown and click **Run**. Authorize this script under your own Google account. It initializes missing headers without replacing existing rows and shows a **private sync key** in a non-blocking window in the spreadsheet tab. The editor execution can finish while that window stays open. Copy that key into a password manager temporarily. It is stored in Script Properties, not in the spreadsheet cells or in these supplied files. Existing keys are preserved when you rerun setup.

If Google displays an unverified-app notice, verify that you are running the exact script you just added in your own account before authorizing it. There is no third-party server to authorize.

To retrieve the key again, reload the Google Sheet and use **Expense Tracker → Connection details**. To invalidate old device access, use **Expense Tracker → Rotate private sync key** and reconnect each device with the new key.

## 3. Deploy your web app

Choose **Deploy → New deployment** and select **Web app**.

- Execute as: **Me** (your own Google account).
- Who has access: **Anyone**.

Deploy and copy the web app URL in the form `https://script.google.com/macros/s/…/exec`. Use the deployed `/exec` URL, not the editor URL or a `/dev` test URL.

The connector authenticates every data request using the private key. Public deployment does not share your spreadsheet. Opening the URL in a browser displays only a service identifier, never financial records. Keep both the URL and key private. Do not put the key into the URL. A Workspace administrator may restrict anonymous web app deployment; use an account that permits it or ask the administrator.

After changing script code later, use **Deploy → Manage deployments → Edit → New version → Deploy** so the existing URL runs the latest code.

## 4. Connect the Android app

Install the supplied APK over your existing app without uninstalling.

Open **Settings → Google account & Sheets sync → Connect Sheets web app**. Enter the `/exec` URL and private sync key. Saving tests the connector and selects its attached spreadsheet automatically. You do not need **Connect Google for Sheets**, **Create expense spreadsheet**, or **Select existing spreadsheet** for this workflow.

Tap **Synchronize now** to upload confirmed records and queued changes. On a new device, connect the same URL/key and use **Restore & reconcile**. Review any reported conflicts. Offline edits remain queued until a successful sync. Android background synchronization remains optional and subject to operating-system scheduling.

The key is stored in Android secure storage, separately from ledger backups. After restoring a backup or installing on another device, enter the key again. Disconnecting the web app removes that device's stored key and leaves local records and your spreadsheet intact. Rotate the key in the spreadsheet to revoke a lost device.

## 5. Check a first sync

Add one small test expense in the app. Synchronize and verify exactly one matching row in Transactions. Synchronize again and confirm the row is not duplicated. Edit it in the app and sync to verify the update. Remove the test expense in the app and sync to verify its deletion tombstone. The app's Last synchronized time and Queued changes count show progress.

Keep sheet names, headers, IDs and Metadata JSON intact. Use the app for financial edits. Do not delete rows to represent transaction deletion; the app uses deletion markers. Avoid simultaneous first writes from multiple devices because Sheets does not provide transaction-level compare-and-swap between sync sessions.

## What synchronizes

Transactions, categories, budgets, monthly summaries, savings goals, recurring expenses, splits, settlements, contacts, wishlist, avoided spending, historical daily budgets, no-spend days, recurring-payment matches, tracked accounts, savings contributions, merchant rules, expense templates, refund plans and optional notification preferences use the existing app sync format. Private receipt/product images, raw SMS messages and email bodies are not sent. Pending and rejected detections remain local.

## Website later

The connector is ready for a future website integration; no website is created or connected by this package. The website should use a trusted server-side adapter or an Apps Script-hosted page, keeping the sync key private. Do not place your private key in publicly served JavaScript. Apps Script ContentService redirects and browser cross-origin restrictions must be handled when implementing that website.

Gmail importing is separate and still needs Google OAuth configuration. SMS detection and all local tracking work without it.

## Troubleshooting

- **Connection works but Synchronize now fails:** connector revision `2026-12-07.1` fixes URL-encoded ranges sent by the app, such as `A2%3AF`. Replace Code.gs with the latest supplied file, save, and deploy a New version using the existing deployment. No APK reinstall or key rotation is required.
- **App says connector could not finish:** save the latest Code.gs, select `diagnoseSetup` in Apps Script and click Run. Inspect the Execution log. It reports configuration booleans and each known tab's header status without printing keys, spreadsheet IDs or financial rows. If `ready` is false, use the failed check to identify the problem. If `ready` is true, publish the saved code using Deploy → Manage deployments → Edit → New version → Deploy, then reconnect using that deployment's `/exec` URL. Merely saving code does not update a deployed web app. Opening the latest URL in a browser should show `connectorVersion: "2026-12-07.2"`. Never paste your private sync key into chat.

- **Old setup appears stuck or times out:** check the spreadsheet tab for the old key alert and close it. Replace Code.gs with the latest supplied file and rerun setupTemplate. The latest setup uses a non-blocking window and skips repeated formatting. Update an existing deployment to a new version afterward. No Android app update is required for this connector fix.

- **Incorrect key:** copy the key again from Connection details.
- **Google sign-in page or HTML response:** redeploy with Execute as Me and access Anyone, then use `/exec`.
- **Connector error:** run setupTemplate, check the exact header names, review script authorization, and deploy the latest script version.
- **Missing key after restoring a backup:** connect the web app again on that device.
- **Temporary failure or busy:** retry later. Apps Script has execution quotas; queued changes remain local.

The client and connector have automated local tests. Deployment, account authorization, quotas and actual cloud sync must be verified using your own deployed URL; they cannot be validated before that URL exists.

References: [Apps Script web apps](https://developers.google.com/apps-script/guides/web), [ContentService redirects](https://developers.google.com/apps-script/guides/content).
