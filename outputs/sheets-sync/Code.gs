const SCHEMA = {
  "Transactions": [
    "Transaction ID",
    "Date",
    "Time",
    "Amount",
    "Currency",
    "Transaction Type",
    "Category",
    "Subcategory",
    "Merchant",
    "Description",
    "Payment Method",
    "Account",
    "Transaction Reference",
    "Source",
    "Essential / Non-essential",
    "Tags",
    "Status",
    "Created At",
    "Updated At",
    "Metadata JSON"
  ],
  "Categories": [
    "Category ID",
    "Name",
    "Icon",
    "Color",
    "Category Budget",
    "Metadata JSON"
  ],
  "Budgets": [
    "Daily Limit",
    "Monthly Limit",
    "Category Limits",
    "Notification Thresholds",
    "Month Overrides",
    "Metadata JSON"
  ],
  "Monthly Summary": [
    "Month",
    "Income",
    "Expenses",
    "Budget",
    "Remaining",
    "Savings"
  ],
  "Savings Goals": [
    "Goal ID",
    "Goal Name",
    "Target Amount",
    "Current Amount",
    "Target Date",
    "Metadata JSON"
  ],
  "Recurring Expenses": [
    "Recurring ID",
    "Subscription Name",
    "Amount",
    "Frequency",
    "Upcoming Payment Date",
    "Metadata JSON"
  ],
  "Split Expenses": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Settlements": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Contacts": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Wishlist": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Avoided Spending": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Daily Budget History": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "No Spend Days": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Recurring Payments": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Accounts": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Savings Contributions": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Merchant Rules": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Expense Templates": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "Refund Plans": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ],
  "User Preferences": [
    "Record ID",
    "Name / Date",
    "Amount",
    "Status",
    "Updated At",
    "Metadata JSON"
  ]
};

// SCHEMA is included above this code in the delivered Code.gs.
// Bound to your private Google Sheet. No OAuth client ID or client secret needed.
const CONNECTOR_VERSION = '2026-12-07.2';
const SIMPLE_PAGES = {
  'Daily Spend': ['Date', 'Category', 'Amount (INR)', 'Note'],
  'Monthly Chart': ['Month', 'Spending (INR)'],
  'Liabilities': ['Name', 'Total owed (INR)', 'Paid (INR)', 'Balance (INR)', 'Due date'],
  'Investments': ['Date', 'Investment', 'Amount (INR)', 'Note'],
};
function onOpen() {
  SpreadsheetApp.getUi().createMenu('Expense Tracker')
    .addItem('Initialize template', 'setupTemplate')
    .addItem('Connection details', 'showConnectionDetails')
    .addItem('Use simple layout', 'simplifyWorkbook')
    .addItem('Refresh simple pages', 'refreshSimplePages')
    .addItem('Rotate private sync key', 'rotateSyncKey').addToUi();
}

function setupTemplate() {
  const book = SpreadsheetApp.getActiveSpreadsheet();
  if (!book) throw new Error('Open Apps Script from Extensions in your spreadsheet.');
  const sheets = new Map(book.getSheets().map(sheet => [sheet.getName(), sheet]));
  Object.keys(SCHEMA).forEach(name => {
    let sheet = sheets.get(name);
    if (!sheet) sheet = book.insertSheet(name);
    ensureHeaders_(sheet, name);
  });
  const properties = PropertiesService.getScriptProperties();
  properties.setProperty('SPREADSHEET_ID', book.getId());
  if (!properties.getProperty('SYNC_KEY')) {
    properties.setProperty('SYNC_KEY', Utilities.getUuid() + Utilities.getUuid());
  }
  if (book.getSheetByName('Daily Spend') && book.getSheetByName('Monthly Chart')) simplifyWorkbook_(book);
  SpreadsheetApp.flush();
  showConnectionDetails();
  return {spreadsheetId: book.getId(), configured: true};
}

// Optional presentation layer. Sync names, headers, rows and keys stay intact.
function simplifyWorkbook() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) throw new Error('Sync is running. Try again shortly.');
  try {
    const book = SpreadsheetApp.getActiveSpreadsheet();
    if (!book) throw new Error('Open this script from your spreadsheet.');
    simplifyWorkbook_(book);
  } finally { lock.releaseLock(); }
}

function simplifyWorkbook_(book) {
  // Reject unrelated tabs with these names before making any changes.
  Object.keys(SIMPLE_PAGES).forEach(name => {
    const sheet = book.getSheetByName(name);
    if (!sheet) return;
    const expected = SIMPLE_PAGES[name];
    const actual = sheet.getRange(5, 1, 1, expected.length).getDisplayValues()[0];
    if (actual.some((v, i) => v !== expected[i])) throw new Error('Existing ' + name + ' tab has a different layout. Rename it first to preserve it.');
  });
  Object.keys(SIMPLE_PAGES).forEach(name => {
    const sheet = book.getSheetByName(name) || book.insertSheet(name);
    sheet.showSheet();
    sheet.getRange(2, 1).setValue(name).setFontSize(16).setFontWeight('bold');
    sheet.getRange(5, 1, 1, SIMPLE_PAGES[name].length).setValues([SIMPLE_PAGES[name]])
      .setBackground('#047857').setFontColor('#FFFFFF').setFontWeight('bold');
    sheet.setFrozenRows(5);
    sheet.setColumnWidths(1, SIMPLE_PAGES[name].length, 170);
    sheet.setHiddenGridlines(true);
  });
  const daily = book.getSheetByName('Daily Spend');
  daily.getRange('A3').setValue('From app sync. Refunds reduce spending. Add or edit expenses in the app.');
  daily.setColumnWidth(4, 400);
  const investments = book.getSheetByName('Investments');
  investments.getRange('A3').setValue('Contributions +, redemptions −. These are cash flows, not portfolio value.');
  investments.setColumnWidth(4, 400);
  const liabilities = book.getSheetByName('Liabilities');
  liabilities.getRange('A3').setValue('Manual sheet tracker. Enter total owed and payments. These rows do not sync to the app.');
  liabilities.getRange('B6:C205').setNumberFormat('"₹"#,##0.00');
  liabilities.getRange('D6:D205').setNumberFormat('"₹"#,##0.00').setFormulas(
    Array.from({length: 200}, (_, i) => ['=IF(OR(A' + (i+6) + '="",B' + (i+6) + '=""),"",B' + (i+6) + '-N(C' + (i+6) + '))']));
  liabilities.getRange('E6:E205').setNumberFormat('dd mmm yyyy');
  const monthly = book.getSheetByName('Monthly Chart');
  monthly.getRange('A3').setValue('Year');
  if (!monthly.getRange('B3').getValue()) monthly.getRange('B3').setValue(Number(Utilities.formatDate(new Date(), 'Asia/Kolkata', 'yyyy')));
  monthly.getRange('D3').setValue('Change the year to review another year.');
  monthly.getRange('A6:B17').setFormulas(Array.from({length:12}, (_, i) => [
    '=TEXT(DATE($B$3,' + (i+1) + ',1),"mmm")',
    '=SUMIFS(\'Daily Spend\'!C:C,\'Daily Spend\'!A:A,">="&DATE($B$3,' + (i+1) + ',1),\'Daily Spend\'!A:A,"<"&DATE($B$3,' + (i+2) + ',1))',
  ]));
  monthly.getRange('A6:A17').setNumberFormat('mmm');
  monthly.getRange('B6:B17').setNumberFormat('"₹"#,##0.00');
  if (!monthly.getCharts().length) monthly.insertChart(monthly.newChart().setChartType(Charts.ChartType.COLUMN)
    .addRange(monthly.getRange('A5:B17')).setPosition(5, 4, 0, 0)
    .setOption('title', 'Monthly spending (INR)').setOption('legend', {position:'none'})
    .setOption('colors', ['#047857']).setOption('vAxis', {format:'₹#,##0.##'}).build());
  PropertiesService.getScriptProperties().setProperty('SIMPLE_LAYOUT', '1');
  refreshSimplePages_(book);
  book.getSheets().forEach(sheet => {
    if (Object.prototype.hasOwnProperty.call(SCHEMA, sheet.getName()) || sheet.getName() === 'Start Here') sheet.hideSheet();
  });
  book.setActiveSheet(daily);
}

function refreshSimplePages() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) throw new Error('Sync is running. Try again shortly.');
  try { refreshSimplePages_(SpreadsheetApp.getActiveSpreadsheet()); }
  finally { lock.releaseLock(); }
}

function simpleRows_(rows, categories) {
  const spending = [], investments = [];
  rows.forEach(row => {
    if (row[16] !== 'confirmed') return;
    const date = String(row[1]);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new Error('Invalid transaction date');
    const amount = Number(row[3]);
    if (String(row[3]).trim() === '' || !Number.isFinite(amount) || amount < 0) throw new Error('Invalid transaction amount');
    const serial = Date.parse(date + 'T00:00:00Z') / 86400000 + 25569;
    const label = categories[row[6]] || row[6] || 'Others';
    const note = row[9] || row[8] || '';
    if (row[5] === 'expense' || row[5] === 'refund') spending.push([serial, label, row[5] === 'refund' ? -amount : amount, note]);
    if (row[5] === 'investment' || row[5] === 'redemption') investments.push([serial, row[8] || label, row[5] === 'redemption' ? -amount : amount, note]);
  });
  spending.sort((a,b) => b[0]-a[0]);
  investments.sort((a,b) => b[0]-a[0]);
  return {spending:spending, investments:investments};
}

function refreshSimplePages_(book) {
  const source = book.getSheetByName('Transactions');
  if (!source) throw new Error('Run setupTemplate first.');
  const categorySheet = book.getSheetByName('Categories');
  const categories = Object.create(null);
  if (categorySheet && categorySheet.getLastRow() > 1) categorySheet.getRange(2,1,categorySheet.getLastRow()-1,2).getValues().forEach(r => { categories[r[0]] = r[1]; });
  const rows = source.getLastRow() > 1 ? source.getRange(2,1,source.getLastRow()-1,20).getValues() : [];
  const report = simpleRows_(rows, categories);
  [['Daily Spend',report.spending],['Investments',report.investments]].forEach(pair => {
    const sheet = book.getSheetByName(pair[0]);
    if (!sheet) throw new Error('Run Use simple layout first.');
    if (sheet.getLastRow() >= 6) sheet.getRange(6,1,sheet.getLastRow()-5,4).clearContent();
    if (!pair[1].length) return;
    const end = pair[1].length + 5;
    if (end > sheet.getMaxRows()) sheet.insertRowsAfter(sheet.getMaxRows(),end-sheet.getMaxRows());
    sheet.getRange(6,1,pair[1].length,4).setValues(pair[1].map(row => row.map(v => typeof v === 'string' && /^[=+@'-]/.test(v) ? "'" + v : v)));
    sheet.getRange(6,1,pair[1].length,1).setNumberFormat('dd mmm yyyy');
    sheet.getRange(6,3,pair[1].length,1).setNumberFormat('"₹"#,##0.00');
  });
  PropertiesService.getScriptProperties().setProperty('SIMPLE_REFRESH_NEEDED', '0');
}

function showConnectionDetails() {
  const properties = PropertiesService.getScriptProperties();
  const key = properties.getProperty('SYNC_KEY');
  if (!key) throw new Error('Run setupTemplate first.');
  const escapedKey = key.replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const html = HtmlService.createHtmlOutput(
    '<!doctype html><html><head><meta charset="utf-8"></head>' +
    '<body style="font:14px Arial,sans-serif;padding:16px;color:#171927">' +
    '<h2 style="font-size:18px">Setup complete</h2>' +
    '<p>Copy this private sync key into the Android app. Keep it private.</p>' +
    '<input aria-label="Private sync key" readonly onclick="this.select()" ' +
    'style="box-sizing:border-box;width:100%;padding:12px;font-family:monospace" value="' + escapedKey + '">' +
    '<p>Deploy as a web app: execute as <b>Me</b>, access <b>Anyone</b>. Enter its <b>/exec</b> URL and this key in the app.</p>' +
    '<p>The script has finished. You can leave this window open without keeping setup running.</p>' +
    '<button onclick="google.script.host.close()">Close</button></body></html>'
  ).setWidth(520).setHeight(340);
  SpreadsheetApp.getUi().showModelessDialog(html, 'Expense Tracker connection');
}

function rotateSyncKey() {
  const ui = SpreadsheetApp.getUi();
  if (ui.alert('Rotate sync key?', 'All connected devices will need the new key.', ui.ButtonSet.YES_NO) !== ui.Button.YES) return;
  PropertiesService.getScriptProperties().setProperty('SYNC_KEY', Utilities.getUuid() + Utilities.getUuid());
  showConnectionDetails();
}

function doGet() {
  return json_({ok: true, service: 'My Expense Tracker connector', protocol: 1, connectorVersion: CONNECTOR_VERSION});
}

// Run from the editor. Logs setup status only: no keys, IDs or financial rows.
function diagnoseSetup() {
  const properties = PropertiesService.getScriptProperties();
  const id = properties.getProperty('SPREADSHEET_ID');
  const key = properties.getProperty('SYNC_KEY') || '';
  const active = SpreadsheetApp.getActiveSpreadsheet();
  const report = {
    connectorVersion: CONNECTOR_VERSION,
    spreadsheetConfigured: Boolean(id),
    privateKeyConfigured: key.length >= 32,
    boundToConfiguredSpreadsheet: Boolean(active && id && active.getId() === id),
    spreadsheetAccessible: false,
    sheets: [],
  };
  if (id) {
    try {
      const book = SpreadsheetApp.openById(id);
      report.spreadsheetAccessible = true;
      const sheets = new Map(book.getSheets().map(s => [s.getName(), s]));
      Object.keys(SCHEMA).forEach(name => {
        const sheet = sheets.get(name);
        const actual = sheet ? sheet.getRange(1, 1, 1, SCHEMA[name].length).getDisplayValues()[0] : [];
        const wrongColumns = SCHEMA[name].map((header, i) => actual[i] === header ? null : i + 1).filter(i => i !== null);
        report.sheets.push({sheet: name, exists: Boolean(sheet), headersMatch: Boolean(sheet) && wrongColumns.length === 0, wrongColumns: wrongColumns});
      });
    } catch (_) {
      report.checkError = 'Cannot inspect the configured spreadsheet. Check the owner account and authorize this script again.';
    }
  }
  report.ready = report.spreadsheetConfigured && report.privateKeyConfigured &&
    report.boundToConfiguredSpreadsheet && report.spreadsheetAccessible &&
    report.sheets.length === Object.keys(SCHEMA).length && report.sheets.every(s => s.headersMatch);
  console.log(JSON.stringify(report, null, 2));
  return report;
}

function doPost(event) {
  let locked = false;
  let stage = 'request';
  const lock = LockService.getScriptLock();
  try {
    const text = event && event.postData && event.postData.contents;
    if (!text || text.length > 10000000) return json_({ok: false, code: 'invalid_request'});
    const input = JSON.parse(text);
    const properties = PropertiesService.getScriptProperties();
    const expected = properties.getProperty('SYNC_KEY') || '';
    if (input.protocol !== 1 || expected.length < 32 || !sameKey_(input.key, expected)) {
      return json_({ok: false, code: 'unauthorized'});
    }
    if (!lock.tryLock(20000)) return json_({ok: false, code: 'busy'});
    locked = true;
    const id = properties.getProperty('SPREADSHEET_ID');
    if (!id) return json_({ok: false, code: 'setup_required'});
    if (input.spreadsheetId && input.spreadsheetId !== id) return json_({ok: false, code: 'wrong_sheet'});
    stage = 'open_spreadsheet';
    const book = SpreadsheetApp.openById(id);
    let data;
    if (input.operation === 'info') {
      stage = 'check_template';
      Object.keys(SCHEMA).forEach(name => {
        const sheet = book.getSheetByName(name);
        if (!sheet) throw connectorError_('missing_tab', name);
        ensureHeaders_(sheet, name);
      });
      data = {spreadsheetId: id, title: book.getName(), protocol: 1};
    } else if (input.operation === 'sheets') {
      stage = 'sync';
      data = dispatch_(book, input);
      const changed = input.method === 'POST' && (input.resource === '/values/Transactions!A2:T:clear' ||
        (input.resource === '/values:batchUpdate' && input.body.data.some(d => /^(Transactions|Categories)!/.test(decodeURIComponent(d.range).replace(/'/g, '')))));
      if (changed && properties.getProperty('SIMPLE_LAYOUT') === '1') {
        properties.setProperty('SIMPLE_REFRESH_NEEDED', '1');
        try { refreshSimplePages_(book); }
        catch (_) { console.error('Simple pages need refresh. Use Expense Tracker > Refresh simple pages. Synced records are retained.'); }
      }
    } else {
      throw new Error('Unsupported operation');
    }
    SpreadsheetApp.flush();
    return json_({ok: true, data: data});
  } catch (error) {
    // Only controlled error codes and known schema names are logged.
    const code = error.connectorCode || (stage === 'open_spreadsheet' ? 'spreadsheet_access' : 'connector_error');
    const sheet = Object.prototype.hasOwnProperty.call(SCHEMA, error.connectorSheet) ? error.connectorSheet : null;
    console.error(JSON.stringify({connectorVersion: CONNECTOR_VERSION, stage: stage, code: code, sheet: sheet}));
    return json_({ok: false, code: code, stage: stage, sheet: sheet, connectorVersion: CONNECTOR_VERSION});
  } finally {
    if (locked) lock.releaseLock();
  }
}

function connectorError_(code, sheet) {
  const error = new Error(code);
  error.connectorCode = code;
  error.connectorSheet = sheet;
  return error;
}

function sameKey_(actual, expected) {
  if (typeof actual !== 'string' || actual.length !== expected.length) return false;
  let difference = 0;
  for (let i = 0; i < expected.length; i++) difference |= actual.charCodeAt(i) ^ expected.charCodeAt(i);
  return difference === 0;
}

function json_(value) {
  return ContentService.createTextOutput(JSON.stringify(value)).setMimeType(ContentService.MimeType.JSON);
}

function ensureHeaders_(sheet, name) {
  const expected = SCHEMA[name];
  const actual = sheet.getRange(1, 1, 1, expected.length).getDisplayValues()[0];
  if (actual.every(cell => cell === '')) {
    sheet.getRange(1, 1, 1, expected.length).setValues([expected]);
  } else if (actual.some((cell, i) => cell !== expected[i])) {
    throw connectorError_('header_mismatch', name);
  }
}

function range_(book, address, values) {
  if (typeof address !== 'string') throw new Error('Invalid range');
  // Uri.path retains escapes for reserved characters such as ':' and quotes.
  // Normalize once before validating against the fixed sheet/range allowlist.
  address = decodeURIComponent(address);
  const match = /^'?([^'!]+)'?!([A-Z]+)([1-9][0-9]*):([A-Z]+)([1-9][0-9]*)?$/.exec(address);
  if (!match || !Object.prototype.hasOwnProperty.call(SCHEMA, match[1])) throw new Error('Invalid sheet');
  const col = s => s.split('').reduce((n, c) => n * 26 + c.charCodeAt(0) - 64, 0);
  const first = col(match[2]), last = col(match[4]);
  const row = Number(match[3]);
  const sheet = book.getSheetByName(match[1]);
  if (!sheet || first > last || last > SCHEMA[match[1]].length || row > 200000) throw new Error('Invalid range');
  let end = match[5] ? Number(match[5]) : Math.max(row, sheet.getLastRow());
  if (values) {
    if (!Array.isArray(values) || !values.length || !match[5] || values.length !== end - row + 1) throw new Error('Invalid rows');
    values.forEach(r => {
      if (!Array.isArray(r) || r.length !== last - first + 1 || r.some(v => v !== null && !['string', 'number', 'boolean'].includes(typeof v))) throw new Error('Invalid cells');
    });
  }
  if (end < row || end > 200000) throw new Error('Invalid rows');
  return {sheet: sheet, row: row, col: first, rows: end - row + 1, cols: last - first + 1, end: end};
}

function dispatch_(book, input) {
  const method = input.method, resource = input.resource, body = input.body || {};
  if (method === 'GET' && resource === '') {
    return {sheets: book.getSheets().map(s => ({properties: {title: s.getName()}}))};
  }
  if (method === 'GET' && resource.startsWith('/values/')) {
    const r = range_(book, resource.substring(8));
    if (r.row > r.sheet.getLastRow()) return {values: []};
    const values = r.sheet.getRange(r.row, r.col, r.rows, r.cols).getValues().map(row => row.map(v => v instanceof Date ? Utilities.formatDate(v, book.getSpreadsheetTimeZone(), 'yyyy-MM-dd') : v));
    while (values.length && values[values.length - 1].every(v => v === '')) values.pop();
    return {values: values};
  }
  if (method === 'POST' && resource === ':batchUpdate') {
    if (!Array.isArray(body.requests)) throw new Error('Missing requests');
    const names = body.requests.map(r => r.addSheet && r.addSheet.properties && r.addSheet.properties.title);
    if (names.some(n => !Object.prototype.hasOwnProperty.call(SCHEMA, n))) throw new Error('Invalid sheet');
    names.forEach(name => {
      const sheet = book.getSheetByName(name) || book.insertSheet(name);
      ensureHeaders_(sheet, name);
    });
    return {};
  }
  if (method === 'POST' && resource === '/values:batchUpdate') {
    if (body.valueInputOption !== 'RAW' || !Array.isArray(body.data)) throw new Error('RAW values required');
    // Validate all operations before applying any writes.
    const operations = body.data.map(d => ({range: range_(book, d.range, d.values), values: d.values}));
    operations.forEach(op => {
      const r = op.range;
      if (r.end > r.sheet.getMaxRows()) r.sheet.insertRowsAfter(r.sheet.getMaxRows(), r.end - r.sheet.getMaxRows());
      const values = op.values.map(row => row.map(v => typeof v === 'string' && /^[=+@'-]/.test(v) ? "'" + v : v));
      // Keep IDs, ISO dates and JSON intact, rather than applying locale coercion.
      r.sheet.getRange(r.row, r.col, r.rows, r.cols).setNumberFormat('@').setValues(values);
    });
    return {};
  }
  if (method === 'POST' && resource === '/values/Transactions!A2:T:clear') {
    const r = range_(book, 'Transactions!A2:T');
    if (r.sheet.getLastRow() >= 2) r.sheet.getRange(r.row, r.col, r.rows, r.cols).clearContent();
    return {};
  }
  throw new Error('Unsupported request');
}
