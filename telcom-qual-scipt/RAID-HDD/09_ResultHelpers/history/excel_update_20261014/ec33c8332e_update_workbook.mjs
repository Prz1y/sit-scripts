import fs from 'node:fs/promises';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const target='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i/SAS卡RAID卡测试用例V1.0_20260624.xlsx';
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(target));
console.log((await wb.inspect({kind:'sheet',include:'id,name',maxChars:1200})).ndjson);
const sheet=wb.worksheets.getItem('RAID卡测试用例');
console.log(JSON.stringify(sheet.getRange('F10:H17').values));
if(process.argv[2]==='inspect'){
 const preview=await wb.render({sheetName:sheet.name,range:'F10:H17',scale:1,format:'png'});
 await fs.writeFile('before.png',new Uint8Array(await preview.arrayBuffer()));
}else{
 const patches=JSON.parse(await fs.readFile('patches.json','utf8'));
 for(const [cell,value] of Object.entries(patches))sheet.getRange(cell).values=[[value]];
 wb.recalculate();
 console.log((await wb.inspect({kind:'region',sheetId:sheet.name,range:'F10:H17',maxChars:3500,tableMaxRows:8,tableMaxCols:3,tableMaxCellChars:220})).ndjson);
 const preview=await wb.render({sheetName:sheet.name,range:'F10:H17',scale:1,format:'png'});
 await fs.writeFile('after.png',new Uint8Array(await preview.arrayBuffer()));
 const out=await SpreadsheetFile.exportXlsx(wb);await out.save('authored.xlsx');
}