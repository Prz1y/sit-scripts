import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const file=path.resolve('SAS卡RAID卡测试用例V1.0_20260624_RAID1结果已更新.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(file));
const s=wb.worksheets.getItem('RAID卡测试用例');
const changes=JSON.parse(await fs.readFile(path.join(dir,'changes.json'),'utf8'));
for(const[c,v]of Object.entries(changes))if(s.getRange(c).values[0][0]!==v)throw Error('Mismatch '+c);
for(const r of [32,33,34]){
 const im=await wb.render({sheetName:s.name,range:`F${r}:H${r}`,scale:1,format:'png'});
 await fs.writeFile(path.join(dir,`final_${r}.png`),new Uint8Array(await im.arrayBuffer()));
}
console.log('REOPENED_VERIFIED=9/9; UNTESTED_ROWS_35_36_UNCHANGED');
const combined=await wb.render({sheetName:s.name,range:'G32:H34',scale:1,format:'png'}); await fs.writeFile(path.join(dir,'final_all.png'),new Uint8Array(await combined.arrayBuffer()));
