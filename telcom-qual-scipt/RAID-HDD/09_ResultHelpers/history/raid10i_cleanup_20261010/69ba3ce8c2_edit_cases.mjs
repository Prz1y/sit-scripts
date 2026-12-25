import fs from 'node:fs/promises';
import {FileBlob, SpreadsheetFile} from '@oai/artifact-tool';
const root='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i';
const out='D:/working2/9月/zcode work space/raid10i_cleanup_20261010';
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(root+'/SAS卡RAID卡测试用例V1.0_20260624.xlsx'));
const sh=wb.worksheets.getItem('RAID卡测试用例');
for(const a of ['G7','H7','G8','G16','G52','H52']) sh.getRange(a).clear({applyTo:'contents'});
sh.getRange('H5').values=[['10i 双卡：2.3.1.24->2.7.0.22\n2026-09-05 download+restart\n证据：版本更新测试\n机器176_ps3cli.log']];
wb.recalculate();
console.log((await wb.inspect({kind:'table',range:'RAID卡测试用例!G5:H16',include:'values,formulas',tableMaxRows:12,tableMaxCols:2,maxChars:2500})).ndjson);
await (await SpreadsheetFile.exportXlsx(wb)).save(out+'/edited_stage.xlsx');
for (const [n,r] of [['case_notes','F5:H16'],['performance','F52:H52']]) {
 const img=await wb.render({sheetName:'RAID卡测试用例',range:r,scale:1.4,format:'png'});
 await fs.writeFile(out+'/'+n+'.png',new Uint8Array(await img.arrayBuffer()));
}
