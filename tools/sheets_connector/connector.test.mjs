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
  constructor(name){this.name=name;this.cells=new Map();this.max=1000;this.raw=[];}
  getName(){return this.name;}
  getLastRow(){return Math.max(0,...[...this.cells.keys()].filter(k=>this.cells.get(k)!=='').map(k=>Number(k.split(':')[0])));}
  getMaxRows(){return this.max;}
  insertRowsAfter(_,n){this.max+=n;}
  setFrozenRows(){formatting++;} setRowHeight(){formatting++;} setColumnWidths(){formatting++;} setColumnWidth(){formatting++;}
  getRange(row,col,rows,cols){
    const sheet=this;
    const range={
      getValues:()=>Array.from({length:rows},(_,r)=>Array.from({length:cols},(_,c)=>sheet.cells.get(`${row+r}:${col+c}`)??'')),
      setValues(values){writes++;sheet.raw.push(values);values.forEach((r,i)=>r.forEach((v,j)=>sheet.cells.set(`${row+i}:${col+j}`,typeof v==='string' && v.startsWith("'")?v.slice(1):v)));return range;},
      clearContent(){for(let i=0;i<rows;i++)for(let j=0;j<cols;j++)sheet.cells.delete(`${row+i}:${col+j}`);return range;},
    };
    range.getDisplayValues=()=>range.getValues().map(r=>r.map(String));
    for(const name of ['setBackground','setFontColor','setFontWeight','setWrap','setNumberFormat']) range[name]=()=>range;
    return range;
  }
}
const sheets=new Map();
const book={
  getId:()=> 'synthetic-sheet-id',getName:()=> 'Test book',getSpreadsheetTimeZone:()=> 'Asia/Kolkata',
  getSheetByName:name=>sheets.get(name),
  insertSheet(name){const sheet=new Sheet(name);sheets.set(name,sheet);return sheet;},
  getSheets:()=>[...sheets.values()],
};
const properties=new Map();
const context=vm.createContext({
  console:{log:message=>logs.push(message),error:message=>logs.push(message)},
  SpreadsheetApp:{getActiveSpreadsheet:()=>book,openById:id=>{assert.equal(id,book.getId());return book;},flush(){},
    getUi:()=>({alert(){blockingAlerts++;},showModelessDialog(){dialogs++;},ButtonSet:{OK:'OK'}})},
  HtmlService:{createHtmlOutput:text=>({text,setWidth(){return this;},setHeight(){return this;}})},
  PropertiesService:{getScriptProperties:()=>({getProperty:k=>properties.get(k),setProperty(k,v){properties.set(k,v);}})},
  Utilities:{getUuid:()=> 'synthetic-test-uuid-with-enough-entropy'},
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
assert.equal(call('POST','/values/Transactions!A2:T:clear',{}).ok,true);
assert.deepEqual(call('GET','/values/Transactions!A2:T').data.values,[]);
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
