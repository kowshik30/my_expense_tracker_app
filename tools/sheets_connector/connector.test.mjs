import fs from 'node:fs/promises';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..');
const schema=JSON.parse(await fs.readFile(path.join(root,'tools/sheets_connector/schema.json'),'utf8'));
const code=await fs.readFile(path.join(root,'outputs/sheets-sync/Code.gs'),'utf8');
const source=await fs.readFile(path.join(root,'tools/sheets_connector/connector.js'),'utf8');
assert.equal(code,'const SCHEMA = '+JSON.stringify(schema,null,2)+';\n\n'+source,'delivered script must match its tested source and schema');
let writes=0, released=0, locked=true, blockingAlerts=0, dialogs=0, formatting=0;
const logs=[];
class Sheet {
  constructor(name){this.name=name;this.cells=new Map();this.max=1000;this.raw=[];this.hidden=false;this.charts=[];}
  getName(){return this.name;}
  getLastRow(){return Math.max(0,...[...this.cells.keys()].filter(k=>this.cells.get(k)!=='').map(k=>Number(k.split(':')[0])));}
  getMaxRows(){return this.max;}
  insertRowsAfter(_,n){this.max+=n;}
  setFrozenRows(){formatting++;} setRowHeight(){formatting++;} setColumnWidths(){formatting++;} setColumnWidth(){formatting++;}
  showSheet(){this.hidden=false;} hideSheet(){this.hidden=true;} setHiddenGridlines(){}
  getCharts(){return this.charts;}
  insertChart(chart){this.charts.push(chart);}
  newChart(){const builder={};for(const name of ['setChartType','addRange','setPosition','setOption'])builder[name]=()=>builder;builder.build=()=>({});return builder;}
  getRange(row,col,rows,cols){
    if(typeof row==='string'){
      const m=/^([A-Z]+)(\d+)(?::([A-Z]+)(\d+))?$/.exec(row);
      assert(m,'Mock supports bounded A1 ranges');
      const column=s=>[...s].reduce((n,c)=>n*26+c.charCodeAt(0)-64,0);
      col=column(m[1]);rows=Number(m[4]??m[2])-Number(m[2])+1;cols=column(m[3]??m[1])-col+1;row=Number(m[2]);
    }
    rows??=1;cols??=1;
    const sheet=this;
    const range={
      getValues:()=>Array.from({length:rows},(_,r)=>Array.from({length:cols},(_,c)=>sheet.cells.get(`${row+r}:${col+c}`)??'')),
      setValues(values){writes++;sheet.raw.push(values);values.forEach((r,i)=>r.forEach((v,j)=>sheet.cells.set(`${row+i}:${col+j}`,typeof v==='string' && v.startsWith("'")?v.slice(1):v)));return range;},
      clearContent(){for(let i=0;i<rows;i++)for(let j=0;j<cols;j++)sheet.cells.delete(`${row+i}:${col+j}`);return range;},
    };
    range.getDisplayValues=()=>range.getValues().map(r=>r.map(String));
    range.getValue=()=>range.getValues()[0][0];
    range.setValue=value=>range.setValues([[value]]);
    range.setFormulas=values=>range.setValues(values);
    for(const name of ['setBackground','setFontColor','setFontWeight','setWrap','setNumberFormat','setFontSize']) range[name]=()=>range;
    return range;
  }
}
const sheets=new Map();
const book={
  getId:()=> 'synthetic-sheet-id',getName:()=> 'Test book',getSpreadsheetTimeZone:()=> 'Asia/Kolkata',
  getSheetByName:name=>sheets.get(name),
  insertSheet(name){const sheet=new Sheet(name);sheets.set(name,sheet);return sheet;},
  getSheets:()=>[...sheets.values()],
  setActiveSheet:()=>{},
};
const properties=new Map();
const context=vm.createContext({
  console:{log:message=>logs.push(message),error:message=>logs.push(message)},
  SpreadsheetApp:{getActiveSpreadsheet:()=>book,openById:id=>{assert.equal(id,book.getId());return book;},flush(){},
    getUi:()=>({alert(){blockingAlerts++;},showModelessDialog(){dialogs++;},ButtonSet:{OK:'OK'}})},
  HtmlService:{createHtmlOutput:text=>({text,setWidth(){return this;},setHeight(){return this;}})},
  PropertiesService:{getScriptProperties:()=>({getProperty:k=>properties.get(k),setProperty(k,v){properties.set(k,v);}})},
  Utilities:{getUuid:()=> 'synthetic-test-uuid-with-enough-entropy',formatDate:()=> '2026'},
  Charts:{ChartType:{COLUMN:'COLUMN'}},
  LockService:{getScriptLock:()=>({tryLock:()=>locked,releaseLock:()=>released++})},
  ContentService:{MimeType:{JSON:'application/json'},createTextOutput:text=>({text,setMimeType(){return this;}})},
});
vm.runInContext(code,context);
const request=(input)=>JSON.parse(context.doPost({postData:{contents:JSON.stringify({protocol:1,key:properties.get('SYNC_KEY'),...input})}}).text);
assert.equal(context.setupTemplate().configured,true);
assert.equal(blockingAlerts,0,'setup must not wait for a spreadsheet alert to close');
assert.equal(dialogs,1,'connection details use a non-blocking dialog');
assert.equal(formatting,0,'setup must not reformat every imported tab');
assert.equal(context.diagnoseSetup().ready,true);
assert(!logs.join('\n').includes(properties.get('SYNC_KEY')),'diagnostics must never log the private key');
assert(!logs.join('\n').includes(book.getId()),'diagnostics must never log the spreadsheet ID');
assert.deepEqual([...sheets.keys()],Object.keys(schema));
const key=properties.get('SYNC_KEY');
assert(key.length>=32);
assert.equal(request({operation:'info'}).data.spreadsheetId,book.getId());
assert.equal(request({operation:'info',key:'wrong'}).code,'unauthorized');
assert.equal(request({operation:'info',spreadsheetId:'other-id'}).code,'wrong_sheet');
const transactions=sheets.get('Transactions');
transactions.cells.set('1:1','Changed header');
assert.equal(context.diagnoseSetup().ready,false);
assert.equal(request({operation:'info'}).code,'header_mismatch');
assert.equal(request({operation:'info'}).sheet,'Transactions');
transactions.cells.set('1:1',schema.Transactions[0]);
const call=(method,resource,body)=>request({operation:'sheets',spreadsheetId:book.getId(),method,resource,body});
assert.equal(call('GET','').data.sheets.length,Object.keys(schema).length);
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,[]);
const values=[['record-id','2026-12-06','12:30:00','125.00','INR','expense','food','','=IMPORTXML("evil")',"'literal text",'Cash','','','manual','Non-essential','','confirmed','2026-12-06','2026-12-06','{}']];
const body={valueInputOption:'RAW',data:[{range:'Transactions!A2:T2',values}]};
assert.equal(call('POST','/values:batchUpdate',body).ok,true);
assert.equal(call('POST','/values:batchUpdate',body).ok,true);
assert.equal(sheets.get('Transactions').getLastRow(),2);
assert.equal(sheets.get('Transactions').raw.at(-1)[0][8],"'=IMPORTXML(\"evil\")");
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,values);
assert.equal(call('GET',"/values/'Wishlist'!A2:F").ok,true);
assert.equal(call('GET','/values/Categories!A2%3AF').ok,true);
assert.equal(call('GET','/values/%27Split%20Expenses%27!A2%3AF').ok,true);
assert.equal(call('GET','/values/Not%20Allowed!A2%3AF').ok,false);
const before=writes;
assert.equal(call('POST','/values:batchUpdate',{valueInputOption:'RAW',data:[...body.data,{range:'Not Allowed!A1:F1',values:[[1,2,3,4,5,6]]}]}).ok,false);
assert.equal(writes,before,'invalid batch must not partially write');
assert.equal(call('POST','/values:batchUpdate',{valueInputOption:'USER_ENTERED',data:body.data}).ok,false);
assert.equal(call('GET','/values/Start Here!A1:B2').ok,false);
assert.equal(call('POST',':batchUpdate',{requests:[{deleteSheet:{sheetId:1}}]}).ok,false);
assert.equal(call('GET','/values/Transactions!A200001:T').ok,false);
context.setupTemplate();
assert.equal(properties.get('SYNC_KEY'),key,'setup must preserve the private key');
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,values,'setup must preserve data');
locked=false;
assert.equal(request({operation:'info'}).code,'busy');
locked=true;
// A simpler presentation must preserve authoritative rows, manual liabilities and credentials.
context.simplifyWorkbook();
assert.equal(properties.get('SYNC_KEY'),key);
assert.equal(properties.get('SIMPLE_LAYOUT'),'1');
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,values);
assert.equal(sheets.get('Daily Spend').getRange('C6').getValue(),125);
assert.deepEqual([...sheets.values()].filter(s=>!s.hidden).map(s=>s.name),['Daily Spend','Monthly Chart','Liabilities','Investments']);
assert.equal(sheets.get('Monthly Chart').charts.length,1);
sheets.get('Liabilities').getRange('A6:C6').setValues([['Manual loan',1000,250]]);
context.simplifyWorkbook();
assert.equal(sheets.get('Monthly Chart').charts.length,1,'repeated setup must not duplicate charts');
assert.deepEqual(sheets.get('Liabilities').getRange('A6:C6').getValues(),[['Manual loan',1000,250]]);
const makeRow=(type,amount,status='confirmed',date='2026-12-06')=>{
  const row=[...values[0]];row[1]=date;row[3]=amount;row[5]=type;row[16]=status;return row;
};
const projected=context.simpleRows_([
  makeRow('expense','100.10'),makeRow('refund','20'),makeRow('investment','50'),makeRow('redemption','10'),
  makeRow('transfer','500'),makeRow('borrowed','1000'),makeRow('loan_repayment','100'),
  makeRow('expense','900','deleted'),makeRow('expense','800','pending'),
],{food:'Food'});
assert.equal(projected.spending.length,2);
assert.equal(projected.spending[0][1],'Food');
assert.equal(projected.spending.reduce((n,r)=>n+Math.round(r[2]*100),0),8010);
assert.deepEqual(Array.from(projected.investments,r=>r[2]),[50,-10]);
assert.throws(()=>context.simpleRows_([makeRow('expense','bad')],{}),/Invalid transaction amount/);
assert.equal(call('POST','/values:batchUpdate',body).ok,true);
assert.equal(sheets.get('Daily Spend').getRange('C6').getValue(),125,'app writes refresh simple pages');
const refresh=context.refreshSimplePages_;
context.refreshSimplePages_=()=>{throw new Error('Synthetic report failure');};
assert.equal(call('POST','/values:batchUpdate',body).ok,true,'report failure must not report authoritative writes as failed');
assert.equal(properties.get('SIMPLE_REFRESH_NEEDED'),'1');
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,values);
context.refreshSimplePages_=refresh;
context.refreshSimplePages();
assert.equal(properties.get('SIMPLE_REFRESH_NEEDED'),'0');
assert.equal(call('POST','/values/Transactions!A2:T:clear',{}).ok,true);
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,[]);
assert.equal(sheets.get('Daily Spend').getRange('C6').getValue(),'','clearing authoritative rows must clear the report');
assert(released>0);
if(process.env.SHEETS_CONTRACT_REQUESTS) {
  const requests=JSON.parse(await fs.readFile(process.env.SHEETS_CONTRACT_REQUESTS,'utf8'));
  for(const input of requests) {
    delete input.key;
    const result=request(input);
    assert.equal(result.ok,true,'Real app request rejected: '+JSON.stringify({method:input.method,resource:input.resource,code:result.code}));
  }
  console.log('Real app request replay passed: '+requests.length+' requests');
}
console.log('Apps Script connector contract tests passed: auth, schema, RAW writes, retries, reads, validation, setup preservation, locking and explicit clearing.');
