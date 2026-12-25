import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import crypto from 'node:crypto';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const s=wb.worksheets.getItem('RAID卡测试用例');
if(s.getRange('C28').values[0][0]!=='OS下手动模拟掉盘及恢复')throw Error('Wrong target');
const changes={F28:'10、模拟掉盘及恢复功能测试\\OS下手动模拟掉盘及恢复\n20261021_host85（含RAID5子目录）',G28:'P',H28:'PASS，2026-10-21，限定单盘拔插及手动恢复。\nRAID1：0:0 PPH9YBXP；RAID5：0:3 PPH9YENP，覆盖2/2。\n拔出均缺盘、降级；插回后手动恢复成员及重建，最终Online/Optl。\nCLI、BMC存储页及设备清单、SEL、现场灯态/照片已留证。\nRAID5未见独立重建SEL，重建起止由控制器事件证实。\n原RAID0及数据已恢复，全盘SHA256一致；热备GHS、/c3不变。\n恢复后RAID0 NAA=223c0001550877b3；无重建任务。\n范围仅RAID1/5各一盘，不代表全部盘位及UG/JBOD覆盖。'};
if(process.argv.includes('--preview')){
 const values={};for(const c of Object.keys(changes))values[c]=s.getRange(c).values[0][0]??null;
 await fs.writeFile(path.join(dir,'baseline.json'),JSON.stringify({sha256:crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex'),values},null,2));
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
 const im=await wb.render({sheetName:s.name,range:'F28:H28',scale:1,format:'png'});await fs.writeFile(path.join(dir,'before.png'),new Uint8Array(await im.arrayBuffer()));
}else{
 const base=JSON.parse(await fs.readFile(path.join(dir,'baseline.json'),'utf8'));
 if(crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex')!==base.sha256)throw Error('Source changed');
 for(const [c,v]of Object.entries(changes))s.getRange(c).values=[[v]];
 s.getRange('A28:H28').format.rowHeight=260;
 wb.recalculate();
 await fs.writeFile(path.join(dir,'inspection.ndjson'),(await wb.inspect({kind:'table',range:'RAID卡测试用例!F28:H28',include:'values,formulas',tableMaxRows:1,tableMaxCols:3,maxChars:5000})).ndjson);
 const im=await wb.render({sheetName:s.name,range:'F28:H28',scale:1,format:'png'});await fs.writeFile(path.join(dir,'after.png'),new Uint8Array(await im.arrayBuffer()));
 await(await SpreadsheetFile.exportXlsx(wb)).save(path.join(dir,'staged.xlsx'));
}
console.log('OK');

