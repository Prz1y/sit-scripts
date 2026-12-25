import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Workbook, SpreadsheetFile } from '@oai/artifact-tool';

const base=path.dirname(fileURLToPath(import.meta.url));
const plans=JSON.parse(await fs.readFile(path.join(base,'classification_plan.json'),'utf8'));
const output='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i/22、性能测试/HDD性能测试/四VD性能测试结果_176_20261014.xlsx';
try { await fs.access(output); throw new Error('Output already exists'); } catch(e) { if(e.code!=='ENOENT') throw e; }
const wb=Workbook.create();
for(const p of plans){
  const sheet=wb.worksheets.add(p.mode);
  sheet.showGridLines=false;
  sheet.getRange('A1:K1').merge();
  sheet.getRange('A1').values=[[p.mode+' 性能测试结果']];
  sheet.getRange('A2:K2').merge();
  sheet.getRange('A2').values=[['176；四VD并发；/c1/v'+p.vd+'；/dev/'+p.disk+'；24/24完成，fio错误0；PASS']];
  sheet.getRange('A4:K4').values=[p.headers];
  sheet.getRange('A5:K28').values=p.values;
  sheet.getRange('A1:K28').format.font={name:'Microsoft YaHei',size:10};
  sheet.getRange('A1:K1').format.font={name:'Microsoft YaHei',size:14,bold:true};
  sheet.getRange('A4:K4').format={fill:'#E7E6E6',font:{name:'Microsoft YaHei',size:10,bold:true}};
  sheet.getRange('A1:K28').format.columnWidth=16;
  sheet.getRange('A1:K28').format.rowHeight=23;
  sheet.getRange('F5:F28').setNumberFormat('0.0');
  sheet.getRange('G5:K28').setNumberFormat('0.000');
  sheet.freezePanes.freezeRows(4);
}
wb.recalculate();
const file=await SpreadsheetFile.exportXlsx(wb);
await file.save(output);
for(const p of plans){
  const preview=await wb.render({sheetName:p.mode,range:'A1:K10',scale:1,format:'png'});
  await fs.writeFile(path.join(base,'combined_'+p.mode+'.png'),new Uint8Array(await preview.arrayBuffer()));
}
console.log(output);
