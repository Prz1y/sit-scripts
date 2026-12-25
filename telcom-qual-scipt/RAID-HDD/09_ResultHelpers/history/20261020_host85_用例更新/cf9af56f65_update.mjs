import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import { FileBlob, SpreadsheetFile } from '@oai/artifact-tool';
const out=path.resolve('outputs/20261020_host85_用例更新');
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const inputBytes=await fs.readFile(input);
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const sheet=wb.worksheets.getItem('RAID卡测试用例');
const before=sheet.getRange('F26:H26').values[0];
if(sheet.getRange('C26').values[0][0]!=='硬盘定位功能、状态设置功能测试')throw Error('Unexpected row');
await fs.writeFile(path.join(out,'baseline.json'),JSON.stringify({sha256:crypto.createHash('sha256').update(inputBytes).digest('hex'),values:before},null,2));
async function render(name){const im=await wb.render({sheetName:sheet.name,range:'F26:H26',scale:1,format:'png'});await fs.writeFile(path.join(out,name),new Uint8Array(await im.arrayBuffer()));}
await render('before.png');
const changes={
 F26:before[0]+'\n最新证据：9、存储控制器功能测试\\硬盘定位功能、状态设置功能测试\\20261020_host85_前置条件复测',
 G26:'P',
 H26:'补测结论：PASS，2026-10-20。\n原直通盘按前置流程：UGood 擦除、\n临时 GHS 巡读；均验证启动/运行/停止，\n操作后恢复 JBOD，最终槽位 2 恢复 GHS。\n三类定位沿用原 OS 已批准命令功能。\nBMC 实际截图：Offline/RAID1 降级，\n随后恢复 Online；真实 SEL 0x93/0x94\n分别为 Drive Fault Asserted/Deasserted。\n最终原 VD 配置不变；未声明全盘完成。'
};
sheet.getRange('F26:H26').values=[[changes.F26,changes.G26,changes.H26]];
wb.recalculate();
const inspection=await wb.inspect({kind:'table',range:'RAID卡测试用例!F26:H26',include:'values,formulas',tableMaxRows:1,tableMaxCols:3,maxChars:3500});
await fs.writeFile(path.join(out,'inspection.ndjson'),inspection.ndjson);
await render('after.png');
const blob=await SpreadsheetFile.exportXlsx(wb);await blob.save(path.join(out,'staged.xlsx'));
await fs.writeFile(path.join(out,'changes.json'),JSON.stringify(changes,null,2),'utf8');
console.log(inspection.ndjson);
