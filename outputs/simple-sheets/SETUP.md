# Simple expense workbook

Four visible pages: Daily Spend, Monthly Chart, Liabilities and Investments.

## Keep your existing Google Sheet and data

1. Open your existing Google Sheet → Extensions → Apps Script.
2. Replace all Code.gs contents with the Code.gs supplied in this folder. Save.
3. Run `setupTemplate` if you have not already initialized the current twenty-tab schema. This preserves existing rows and the private key.
4. Select `simplifyWorkbook` and click Run. This adds the four simple pages and hides the technical sync tabs. It does not delete them.
5. Deploy → Manage deployments → Edit → New version → Deploy. Keep the existing deployment URL and private key in the app.
6. Tap Synchronize now. Daily Spend, Investments and the monthly chart update through the Apps Script connector. No APK update is required.

Do not import the blank XLSX over an existing spreadsheet. The script applies this layout to your existing sheet instead.

## New spreadsheet only

Upload My-Expense-Tracker-Simple.xlsx, open it in Google Sheets, then File → Save as Google Sheets. In that converted sheet, add the supplied Code.gs in Extensions → Apps Script. Run setupTemplate. The script creates and hides the technical sync tabs, retaining only four visible pages. Deploy as a web app, execute as Me, access Anyone. Connect its /exec URL and private key in the app's Sheets web app settings.

## Using the pages

- Daily Spend has Date, Category, Amount and Note. Add and edit transactions in the app. Only confirmed expenses and refunds appear. Refunds are negative on the refund date. Transfers, borrowing, loan repayments and investments are excluded from spending, matching the app's consumption classification.
- Monthly Chart shows calendar-month net spending in INR. Change the year in B3 to review another year. The native chart is linked to the monthly totals.
- Liabilities is a manual tracker for Name, Total owed, Paid, Balance and Due date. Balance equals total owed minus paid. There are 200 prepared rows. These manual rows stay in this spreadsheet and are not backed up or restored by the app. Leave calculated balance cells intact.
- Investments shows confirmed investment contributions as positive amounts and redemptions as negative amounts. This is contribution cash flow, not market value, returns or actual savings.

Daily Spend and Investments are regenerated from Transactions on each relevant web-app sync write. Do not enter manual rows on these two report pages. Existing liability inputs are preserved when reapplying the layout. Unrelated custom tabs are left visible and intact.

If a report looks stale, reload the spreadsheet and choose Expense Tracker → Refresh simple pages. This is also needed after direct edits to technical tabs or synchronization through the separate OAuth transport. A failed report refresh does not undo successful app sync writes. The app's authoritative ledger and underlying Transactions tab remain unchanged.

Technical tabs can be inspected with View → Hidden sheets. Keep their names, columns and IDs intact. Hiding is for simpler navigation, not access control.

Local checks cover sync compatibility, data/key preservation, automatic report refresh, refund/transfer classification, calendar-month cutoffs and liability balances. All four pages were rendered and inspected. Live Google account authorization, import, deployment and cloud execution have not been performed here.
