import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {Workbook, SpreadsheetFile} from '@oai/artifact-tool';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const out = path.join(root, 'outputs/sheets-sync');
await fs.mkdir(out, {recursive: true});
const schema = JSON.parse(await fs.readFile(path.join(here, 'schema.json'), 'utf8'));
const source = await fs.readFile(path.join(here, 'connector.js'), 'utf8');
await fs.writeFile(path.join(out, 'Code.gs'), 'const SCHEMA = ' + JSON.stringify(schema, null, 2) + ';\n\n' + source);
const wb = Workbook.create();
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
