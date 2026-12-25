import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import crypto from 'node:crypto';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const s=wb.worksheets.getItem('RAID卡测试用例');
if(s.getRange('C32').values[0][0]!=='Global Hot Spare功能测试'||s.getRange('C34').values[0][0]!=='系统下重建功能测试')throw Error('Wrong targets');
const changes={
 F32:'11、Global Hot Spare&Copyback功能测试\\Global Hot Spare功能测试\\20261021_host176_RAID1',G32:'Pending',H32:'2026-10-21，176，RAID1功能PASS。\n全局热备设置成功，拔成员盘后自动接管。\n16:17:54–16:19:55重建完成，约121秒。\nVD0恢复Optimal，成员65:13、65:5 Online。\nCLI、SEL及BMC Redfish证据已保存。\n完整验收待补BMC web及独立降级SEL。',
 F33:'11、Global Hot Spare&Copyback功能测试\\Copyback功能测试\\20261021_host176_RAID1',G33:'Pending',H33:'2026-10-21，176，RAID1功能PASS。\n替换盘66J94GML插入原65:4，自动回拷。\n16:26:05–16:28:05完成，约120秒。\nVD0 Optimal，65:4、65:5 Online。\n原热备65:13自动恢复GHS，SEL起止齐全。\n完整验收待补BMC web并核实热备显示。',
 F34:'12、重建功能测试\\系统下重建功能测试\\20261021_host176_RAID1',G34:'Pending',H34:'2026-10-21，176，RAID1功能PASS。\n仅记录本轮成功的拔盘、换盘和自动重建。\n拔65:13后降级，现场确认故障灯亮。\n替换盘66JP8LNL插入65:13后自动重建。\n16:46:35–16:48:37完成，约122秒。\nVD0 Optimal，65:13、65:5 Online。\n已留CLI、SEL、BMC Redfish及现场证据。\n完整验收待补重建灯态及BMC web。'
};
if(process.argv.includes('--preview')){
 const values={};for(const c of Object.keys(changes))values[c]=s.getRange(c).values[0][0]??null;
 await fs.writeFile(path.join(dir,'baseline.json'),JSON.stringify({sha256:crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex'),values},null,2));
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
}else{
 const base=JSON.parse(await fs.readFile(path.join(dir,'baseline.json'),'utf8'));
 if(crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex')!==base.sha256)throw Error('Source changed');
 for(const [c,v]of Object.entries(changes))s.getRange(c).values=[[v]];
 for(const r of [32,33,34])s.getRange(`A${r}:H${r}`).format.rowHeight=160;
 wb.recalculate();
 await(await SpreadsheetFile.exportXlsx(wb)).save(path.join(dir,'staged.xlsx'));
}
for(const r of [32,33,34]){
 const im=await wb.render({sheetName:s.name,range:`F${r}:H${r}`,scale:1,format:'png'});
 await fs.writeFile(path.join(dir,(process.argv.includes('--preview')?'before_':'after_')+r+'.png'),new Uint8Array(await im.arrayBuffer()));
}
console.log('OK');
