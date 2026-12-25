import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import crypto from 'node:crypto';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const s=wb.worksheets.getItem('RAID卡测试用例');
if(s.getRange('C39').values[0][0]!=='bootdrive硬盘定序')throw Error('Wrong target');
const changes={F39:'14、bootdrive硬盘定序\\bootdrive硬盘定序\n20261021_host176_VD11\n20261021_host176_JBOD',G39:'P',H39:'PASS，2026-10-21，176。\n主机SN QMR805KC0006A。\nVD、JBOD各3/3项通过。\nVD11：on/off/on成功，查询VD:11。\n重启后sg10变为sg1。\nJBOD 65:15，SN 69HV1E3E。\non/off/on成功，查询PD:65_15。\n重启后/dev/sdb、sg1，卡下SG ID最小。\n最终65:15为JBOD BootDrive。\n原VD11已删除，其余10个VD Optimal。\n系统盘仍/dev/sda、sg0；原始证据已留存。'};
if(process.argv.includes('--preview')){
 const values={};for(const c of Object.keys(changes))values[c]=s.getRange(c).values[0][0]??null;
 await fs.writeFile(path.join(dir,'baseline.json'),JSON.stringify({sha256:crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex'),values},null,2));
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
}else{
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
 const base=JSON.parse(await fs.readFile(path.join(dir,'baseline.json'),'utf8'));
 if(crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex')!==base.sha256)throw Error('Source changed');
 for(const [c,v]of Object.entries(changes))s.getRange(c).values=[[v]];
 s.getRange('A39:H39').format.rowHeight=180;
 wb.recalculate();
 await(await SpreadsheetFile.exportXlsx(wb)).save(path.join(dir,'staged.xlsx'));
}
const im=await wb.render({sheetName:s.name,range:'F39:H39',scale:1,format:'png'});
await fs.writeFile(path.join(dir,process.argv.includes('--preview')?'before.png':'after.png'),new Uint8Array(await im.arrayBuffer()));
console.log('OK');
