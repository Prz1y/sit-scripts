import fs from 'node:fs/promises';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir='D:/working2/9月/zcode work space/20261102_768T_reuse_tests';
const input='D:/working2/9月/中国电信天翼云海光JDM项目CTC NVMe硬盘兼容性测试/7.68T/天翼云SSD&HDD测试用例7.68T_V1.7_20251125.xlsx';
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
if(process.argv.includes('--before')){
 const p=await wb.render({sheetName:'SSD测试项',range:'H87:I95',scale:1,format:'png'});
 await fs.writeFile(`${dir}/before.png`,new Uint8Array(await p.arrayBuffer()));process.exit(0);
}
const outcomes=JSON.parse(await fs.readFile(`${dir}/outcomes.json`,'utf8'));
const sheet=wb.worksheets.getItem('SSD测试项');const edits={};
for(const [r,data] of Object.entries(outcomes)){
 if(data.result!=='P')continue;
 const snCount=new Set(data.records.map(x=>x.sn).filter(Boolean)).size;
 const desc=data.note??`2026-11-02: Reused the validated 6.4TB procedure on CTC CTCU43A217T600 7.68TB. ${data.records.length} successful records across ${snCount} drives.`;
 const note=desc+'\nEvidence: '+data.path;
 const old=sheet.getRange(`I${r}`).values[0][0];
 const replaceOwnNote=old&&String(old).includes(data.path)&&String(old).startsWith('2026-11-02: Reused the validated 6.4TB procedure');
 const newNote=replaceOwnNote?note:old&&String(old).includes(data.path)?old:old?old+'\n'+note:note;
 for(const [a,v] of [[`H${r}`,'P'],[`I${r}`,newNote]]){sheet.getRange(a).values=[[v]];edits[a]=v;}
}
wb.recalculate();
await fs.writeFile(`${dir}/wb_edits.json`,JSON.stringify(edits,null,2));
const backup=`${dir}/before_writeback_${Date.now()}.xlsx`;
await fs.copyFile(input,backup);
await fs.writeFile(`${dir}/writeback_state.json`,JSON.stringify({backup,input,rows:Object.keys(outcomes)}));
const file=await SpreadsheetFile.exportXlsx(wb);await file.save(`${dir}/candidate.xlsx`);
console.log('Authored result updates:',Object.keys(outcomes).join(','));
