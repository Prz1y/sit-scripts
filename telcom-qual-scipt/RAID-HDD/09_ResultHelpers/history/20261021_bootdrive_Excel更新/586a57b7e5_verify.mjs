import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx')));
const sheet=wb.worksheets.getItem('RAID卡测试用例');
const changes=JSON.parse(await fs.readFile(path.join(dir,'changes.json'),'utf8'));
for(const [cell,value]of Object.entries(changes))if(sheet.getRange(cell).values[0][0]!==value)throw Error('Mismatch '+cell);
const inspection=await wb.inspect({kind:'table',range:'RAID卡测试用例!F39:H39',include:'values,formulas',tableMaxRows:1,tableMaxCols:3,maxChars:5000});
await fs.writeFile(path.join(dir,'final_inspection.ndjson'),inspection.ndjson);
const image=await wb.render({sheetName:sheet.name,range:'F39:H39',scale:1,format:'png'});
await fs.writeFile(path.join(dir,'final.png'),new Uint8Array(await image.arrayBuffer()));
console.log('FINAL_WORKBOOK_REOPENED_AND_VERIFIED=3/3');

