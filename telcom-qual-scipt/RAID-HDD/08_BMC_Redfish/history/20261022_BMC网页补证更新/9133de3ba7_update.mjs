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
H32:'2026-10-21，176，RAID1功能PASS。\n16:17:54–16:19:55重建完成，约121秒。\nGHS创建、降级、重建及Optimal网页已留证。\n网页事件36309/36316/36317/36324。\n系统日志158/160/161与网页对应。\n独立RAID降级SEL未见，整项Pending。\n截图见本用例目录BMC网页补证。',
H33:'2026-10-21，176，RAID1功能PASS。\n16:26:05–16:28:05自动回拷完成，120秒。\n目标Online、原热备恢复GHS，网页已留证。\n网页事件36335/36342/36338/36340。\n系统日志164/168/169与网页对应。\n物理盘状态显示差异待核实，整项Pending。\n截图见本用例目录BMC网页补证。',
G34:'P',
H34:'PASS，限定2026-10-21成功的RAID1轮次。\n换盘后自动重建，未手动启动重建。\n16:46:35–16:48:37完成，约122秒。\nVD0 Optimal，65:13、65:5 Online。\n网页事件36394/36401/36399/36398。\n系统日志174/188/192/193核对一致。\nCLI、BMC网页及SEL成功证据齐全。\n截图见本用例目录BMC网页补证。'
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
const im=await wb.render({sheetName:s.name,range:'G32:H34',scale:1,format:'png'});
await fs.writeFile(path.join(dir,process.argv.includes('--preview')?'before.png':'after.png'),new Uint8Array(await im.arrayBuffer()));
console.log('OK');
