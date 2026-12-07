import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {Workbook, SpreadsheetFile} from '@oai/artifact-tool';
import vm from 'node:vm';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const simple = process.argv.includes('--simple');
const out = path.join(root, simple ? 'outputs/simple-sheets' : 'outputs/sheets-sync');
await fs.mkdir(out, {recursive: true});
const schema = JSON.parse(await fs.readFile(path.join(here, 'schema.json'), 'utf8'));
const source = await fs.readFile(path.join(here, 'connector.js'), 'utf8');
await fs.writeFile(path.join(out, 'Code.gs'), 'const SCHEMA = ' + JSON.stringify(schema, null, 2) + ';\n\n' + source);
const wb = Workbook.create();
if (simple) {
  const context = vm.createContext({});
  vm.runInContext(source, context);
  const pages = JSON.parse(vm.runInContext('JSON.stringify(SIMPLE_PAGES)', context));
  for (const [name, headers] of Object.entries(pages)) {
    const sheet = wb.worksheets.add(name);
    sheet.showGridLines = false;
    sheet.getRangeByIndexes(0,0,24,Math.max(headers.length, 4)).format.font = {name:'Arial',size:11,color:'#0F172A'};
    sheet.getRangeByIndexes(0,0,24,Math.max(headers.length, 4)).format.columnWidth = 23;
    sheet.getRangeByIndexes(0,0,24,Math.max(headers.length, 4)).format.rowHeight = 25;
    sheet.getRange('A2').values = [[name]];
    sheet.getRange('A2').format.font = {name:'Arial',size:16,bold:true,color:'#047857'};
    sheet.getRangeByIndexes(4,0,1,headers.length).values = [headers];
    sheet.getRangeByIndexes(4,0,1,headers.length).format = {fill:'#047857',font:{name:'Arial',size:11,bold:true,color:'#FFFFFF'},rowHeight:32,horizontalAlignment:'center'};
    sheet.tabColor = '#047857';
    if (name !== 'Monthly Chart') sheet.freezePanes.freezeRows(5);
  }
  const daily = wb.worksheets.getItem('Daily Spend');
  daily.getRange('A3').values = [['From app sync. Refunds reduce spending. Add or edit expenses in the app.']];
  daily.getRange('D:D').format.columnWidth = 44;
  daily.getRange('A6:A205').setNumberFormat('dd mmm yyyy');
  daily.getRange('C6:C205').setNumberFormat('"₹"#,##0.00');
  const investments = wb.worksheets.getItem('Investments');
  investments.getRange('A3').values = [['Contributions +, redemptions −. These are cash flows, not portfolio value.']];
  investments.getRange('D:D').format.columnWidth = 44;
  investments.getRange('A6:A205').setNumberFormat('dd mmm yyyy');
  investments.getRange('C6:C205').setNumberFormat('"₹"#,##0.00');
  const liabilities = wb.worksheets.getItem('Liabilities');
  liabilities.getRange('A3').values = [['Manual sheet tracker. Enter total owed and payments. These rows do not sync to the app.']];
  liabilities.getRange('B6:C205').format.font = {name:'Arial',size:11,color:'#1D4ED8'};
  liabilities.getRange('B6:D205').setNumberFormat('"₹"#,##0.00');
  liabilities.getRange('E6:E205').setNumberFormat('dd mmm yyyy');
  liabilities.getRange('D6:D205').formulas = Array.from({length:200},(_,i)=>['=IF(OR(A'+(i+6)+'="",B'+(i+6)+'=""),"",B'+(i+6)+'-N(C'+(i+6)+'))']);
  const monthly = wb.worksheets.getItem('Monthly Chart');
  monthly.getRange('A3:B3').values = [['Year', Number(new Intl.DateTimeFormat('en',{year:'numeric',timeZone:'Asia/Kolkata'}).format(new Date()))]];
  monthly.getRange('B3').format.font = {name:'Arial',size:11,color:'#1D4ED8',bold:true};
  monthly.getRange('D3').values = [['Change the year to review another year.']];
  monthly.getRange('A6:B17').formulas = Array.from({length:12},(_,i)=>[
    '=TEXT(DATE($B$3,'+(i+1)+',1),"mmm")',
    '=SUMIFS(\'Daily Spend\'!C:C,\'Daily Spend\'!A:A,">="&DATE($B$3,'+(i+1)+',1),\'Daily Spend\'!A:A,"<"&DATE($B$3,'+(i+2)+',1))',
  ]);
  monthly.getRange('A6:A17').setNumberFormat('mmm');
  monthly.getRange('B6:B17').setNumberFormat('"₹"#,##0.00');
  const chart = monthly.charts.add('bar', monthly.getRange('A5:B17'));
  chart.title = 'Monthly spending (INR)';
  chart.titleTextStyle.fontSize = 14;
  chart.titleTextStyle.typeface = 'Arial';
  chart.hasLegend = false;
  chart.series.items[0].fill = '#047857';
  chart.xAxis = {axisType:'textAxis',textStyle:{typeface:'Arial',fontSize:11}};
  chart.yAxis = {numberFormatCode:'₹#,##0',numberFormatSourceLinked:false,textStyle:{typeface:'Arial',fontSize:11}};
  chart.setPosition('D5','K19');
  // Disposable synthetic checks. Restore every input before exporting the empty template.
  const serial = date => Date.parse(date+'T00:00:00Z')/86400000+25569;
  monthly.getRange('B3').values = [[2026]];
  daily.getRange('A6:D9').values = [[serial('2026-01-01'),'Food',100,''],[serial('2026-01-31'),'Food',-20,'Refund'],[serial('2026-02-01'),'Food',40,''],[serial('2025-01-01'),'Food',500,'']];
  liabilities.getRange('A6:C6').values = [['Synthetic loan',1000,250]];
  wb.recalculate();
  const assert = (await import('node:assert/strict')).default;
  assert.equal(monthly.getRange('B6').values[0][0],80);
  assert.equal(monthly.getRange('B7').values[0][0],40);
  assert.equal(liabilities.getRange('D6').values[0][0],750);
  daily.getRange('A6:D9').clear({applyTo:'contents'});
  liabilities.getRange('A6:C6').clear({applyTo:'contents'});
  monthly.getRange('B3').values = [[Number(new Intl.DateTimeFormat('en',{year:'numeric',timeZone:'Asia/Kolkata'}).format(new Date()))]];
  wb.recalculate();
  for (const name of Object.keys(pages)) {
    const range = name === 'Monthly Chart' ? 'A1:K20' : name === 'Liabilities' ? 'A1:F13' : 'A1:E13';
    const preview = await wb.render({sheetName:name,range,scale:1,format:'png'});
    await fs.writeFile(path.join(out,'preview-'+name.toLowerCase().replaceAll(' ','-')+'.png'),new Uint8Array(await preview.arrayBuffer()));
  }
  console.log((await wb.inspect({kind:'match',searchTerm:'#REF!|#DIV/0!|#VALUE!|#NAME\\?|#NUM!',options:{useRegex:true,maxResults:10},summary:'Simple workbook formula check'})).ndjson);
  const xlsx = await SpreadsheetFile.exportXlsx(wb);
  await xlsx.save(path.join(out,'My-Expense-Tracker-Simple.xlsx'));
  console.log('Exported simple workbook. Monthly cutoff/refund and liability balance checks passed.');
} else {
const guide = wb.worksheets.add('Start Here');
guide.showGridLines = false;
guide.getRange('A1:B17').format.font = {name: 'Arial', size: 11, color: '#171927'};
guide.getRange('A:A').format.columnWidth = 30;
guide.getRange('B:B').format.columnWidth = 104;
guide.getRange('A2').values = [['My Expense Tracker']];
guide.getRange('A2').format.font = {name: 'Arial', size: 16, bold: true, color: '#263459'};
guide.getRange('A4:B4').values = [['Setup', 'What to do']];
guide.getRange('A4:B4').format = {fill: '#263459', font: {name: 'Arial', size: 11, bold: true, color: '#FFFFFF'}, rowHeight: 28};
guide.getRange('A5:B15').values = [
  ['1. Import', 'Upload this workbook to Google Drive, open with Google Sheets, then use File → Save as Google Sheets.'],
  ['2. Add connector', 'Open Extensions → Apps Script. Replace Code.gs with the supplied Code.gs file and save.'],
  ['3. Initialize', 'Select setupTemplate and click Run. Authorize your own script to access your spreadsheet.'],
  ['4. Copy private key', 'Copy the private sync key shown by setup. Keep it out of shared documents and URLs.'],
  ['5. Deploy', 'Deploy → New deployment → Web app. Execute as Me. Who has access: Anyone. Copy the /exec URL.'],
  ['6. Connect app', 'Settings → Google account & Sheets sync → Connect Sheets web app. Enter the URL and private key.'],
  ['7. Synchronize', 'Tap Synchronize now to upload queued records. Restore & reconcile retrieves cloud records by ID.'],
  ['Spreadsheet ownership', 'Keep this spreadsheet private. The web app requires your sync key for every data request.'],
  ['Editing records', 'Use the app to add or edit records. Preserve sheet names, header rows, record IDs and Metadata JSON.'],
  ['New device', 'Enter the same URL and key, then Restore & reconcile. Receipt images stay on the original device.'],
  ['Optional Google access', 'This connector needs no OAuth client ID in the app. Gmail import still needs its separate Google setup.'],
];
guide.getRange('A5:B15').format.wrapText = true;
guide.getRange('A5:B15').format.verticalAlignment = 'center';
guide.getRange('A5:B15').format.rowHeight = 46;
guide.getRange('A5:A11').format.font = {name:'Arial', size:11, bold:true, color:'#263459'};
guide.getRange('B5:B11').format.fill = '#F0F2FA';
guide.tabColor = '#263459';

for (const [name, headers] of Object.entries(schema)) {
  const sheet = wb.worksheets.add(name);
  sheet.showGridLines = false;
  const width = headers.length;
  sheet.getRangeByIndexes(0, 0, 1, width).values = [headers];
  sheet.getRangeByIndexes(0, 0, 20, width).format.font = {name:'Arial',size:11,color:'#171927'};
  sheet.getRangeByIndexes(0, 0, 1, width).format = {
    fill:'#263459',font:{name:'Arial',size:11,bold:true,color:'#FFFFFF'},
    rowHeight:48,wrapText:true,verticalAlignment:'center',horizontalAlignment:'center',
  };
  sheet.getRangeByIndexes(0, 0, 20, width).format.columnWidth = 25;
  sheet.getRangeByIndexes(0, width - 1, 20, 1).format.columnWidth = 36;
  sheet.freezePanes.freezeRows(1);
}
wb.recalculate();
console.log((await wb.inspect({kind:'sheet',include:'id,name',maxChars:3000})).ndjson);
console.log((await wb.inspect({kind:'match',searchTerm:'#REF!|#DIV/0!|#VALUE!|#NAME\\?|#NUM!',options:{useRegex:true,maxResults:20},summary:'Template error scan'})).ndjson);
for (const name of ['Start Here', ...Object.keys(schema)]) {
  const range = name === 'Start Here' ? 'A1:B15' : 'A1:F4';
  const preview = await wb.render({sheetName:name,range,scale:1,format:'png'});
  await fs.writeFile(path.join(out, 'preview-' + name.replaceAll(' ', '-').toLowerCase() + '.png'),new Uint8Array(await preview.arrayBuffer()));
}
const xlsx = await SpreadsheetFile.exportXlsx(wb);
await xlsx.save(path.join(out, 'My-Expense-Tracker-Template.xlsx'));
console.log('Exported template and Code.gs');
}
