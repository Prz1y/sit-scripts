import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const s=wb.worksheets.getItem('RAID卡测试用例');
if(s.getRange('C14').values[0][0]!=='存储控制器驱动卸载加载测试')throw Error('Wrong target');
const changes={"G14": "P", "H14": "PASS，2026-10-22，176。\n12盘UGood、无VD；ps3stor 2.9.0.13。\n卸载/加载退出码均为0，绑定及参数恢复一致。\n系统日志无相关故障error/fail/warning。\nBMC审计日志及SEL无新增，系统盘正常。"};
if(process.argv.includes('--preview')){
 const values={};for(const c of Object.keys(changes))values[c]=s.getRange(c).values[0][0]??null;
 await fs.writeFile(path.join(dir,'baseline.json'),JSON.stringify({sha256:crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex'),values},null,2));
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
}else{
 const b=JSON.parse(await fs.readFile(path.join(dir,'baseline.json'),'utf8'));
 if(crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex')!==b.sha256)throw Error('Source changed');
 for(const [cell,val]of Object.entries(changes))s.getRange(cell).values=[[val]];
 wb.recalculate();
 await(await SpreadsheetFile.exportXlsx(wb)).save(path.join(dir,'staged.xlsx'));
}
const im=await wb.render({sheetName:s.name,range:'G14:H14',scale:1,format:'png'});
await fs.writeFile(path.join(dir,process.argv.includes('--preview')?'before.png':'after.png'),new Uint8Array(await im.arrayBuffer()));
console.log('OK');
