import fs from 'node:fs/promises';
import path from 'node:path';
import { FileBlob, SpreadsheetFile } from '@oai/artifact-tool';
const out=path.resolve('outputs/20261016_host85_第9项用例更新');
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const sheet=wb.worksheets.getItem('RAID卡测试用例');
async function render(name){const im=await wb.render({sheetName:sheet.name,range:'F26:H26',scale:1,format:'png'});await fs.writeFile(path.join(out,name),new Uint8Array(await im.arrayBuffer()));}
if(process.argv.includes('--inspect')){
 console.log((await wb.inspect({kind:'table',range:'RAID卡测试用例!F26:H26',include:'values,formulas',tableMaxRows:1,tableMaxCols:3,maxChars:2000})).ndjson);
 await render('before.png');
}else{
 const changes={
 F26:'9、存储控制器功能测试\\硬盘定位功能、状态设置功能测试\\20261014_host85_OS\n9、存储控制器功能测试\\硬盘定位功能、状态设置功能测试\\20261015_host85_补测\n补测结论：outputs\\20261015_host85_第9项补测\\补测结论.md',
 G26:'F',
 H26:'补测结论：F（未满足全部验收），2026-10-16。\n已通过：原 OS 成功范围、三类定位并行启停、\n7 块成员盘并发巡读及完成。\nJBOD 直接擦除失败：20a0021f。\nJBOD 巡读未运行；SEL 无新增记录。\nBMC 的 JBOD 状态更新经用户确认，\n其他操作的 BMC 页面更新缺证据。\n槽位 2 已恢复 GHS，原 VD 配置保持一致。'
 };
 for(const [cell,value] of Object.entries(changes))sheet.getRange(cell).values=[[value]];
 wb.recalculate();
 console.log((await wb.inspect({kind:'table',range:'RAID卡测试用例!F26:H26',include:'values,formulas',tableMaxRows:1,tableMaxCols:3,maxChars:2500})).ndjson);
 await render('after.png');
 const blob=await SpreadsheetFile.exportXlsx(wb);await blob.save(path.join(out,'staged.xlsx'));
 await fs.writeFile(path.join(out,'changes.json'),JSON.stringify(changes,null,2),'utf8');
}
