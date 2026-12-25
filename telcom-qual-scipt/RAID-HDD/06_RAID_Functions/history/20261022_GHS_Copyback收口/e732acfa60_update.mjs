import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const s=wb.worksheets.getItem('RAID卡测试用例');
if(s.getRange('C32').values[0][0]!=='Global Hot Spare功能测试'||s.getRange('C34').values[0][0]!=='系统下重建功能测试')throw Error('Wrong targets');
const changes={
  "G32": "P",
  "H32": "PASS，限定2026-10-21成功的RAID1轮次。\n热备自动接管并重建完成，约121秒。\nBMC网页36316/36315明确记录RAID降级。\nRAID卡Code163/407同样记录降级。\n按确认口径，以BMC/卡日志替代降级SEL。\n系统日志158/160/161及完成状态一致。\n网页截图及原始日志已留证。",
  "G33": "P",
  "H33": "PASS，限定2026-10-21成功的RAID1轮次。\n16:26:05–16:28:05自动回拷完成，120秒。\n目标盘Online，原热备恢复GHS。\n网页36335/36342/36338/36340已核对。\n系统日志164/168/169与CLI相互印证。\nBMC物理盘页面需重启OS后刷新状态。\n按确认口径，旧显示不作为回拷异常。"
};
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
const im=await wb.render({sheetName:s.name,range:'G32:H33',scale:1,format:'png'});
await fs.writeFile(path.join(dir,process.argv.includes('--preview')?'before.png':'after.png'),new Uint8Array(await im.arrayBuffer()));
console.log('OK');
