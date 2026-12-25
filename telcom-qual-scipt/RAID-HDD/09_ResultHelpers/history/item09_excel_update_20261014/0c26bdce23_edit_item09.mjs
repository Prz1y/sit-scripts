import fs from 'node:fs/promises';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir='D:/working2/9月/zcode work space/item09_excel_update_20261014';
const path='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i/SAS卡RAID卡测试用例V1.0_20260624.xlsx';
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(path));
const sheet=wb.worksheets.getItemAt(0);
const edit=process.argv.includes('--edit');
const changes={
 H22:'按要求跳过，本轮仅执行OS内测试。',
 F23:'9、存储控制器功能测试\\创建RAID功能测试\\20261014_host85_OS',G23:'P',H23:'OS成功范围：RAID0/1/5/10/50创建成功，状态回读Optimal。\n成功的参数修改命令及回读已归档。',
 F24:'9、存储控制器功能测试\\删除RAID功能测试\\20261014_host85_OS',G24:'P',H24:'OS测试：RAID0/1/5/10/50删除成功，删除后逻辑卷清单为空。',
 F25:'9、存储控制器功能测试\\重建RAID功能测试\\20261014_host85_热备重测',G25:'P',H25:'已配置GHS热备；拔盘后自动重建。\n热备GHS→Rebuild→Online，RAID1恢复Optimal。\nSEL重建开始/结束记录齐全。',
 F26:'9、存储控制器功能测试\\硬盘定位功能、状态设置功能测试\\20261014_host85_OS',G26:'P',H26:'OS成功范围：UG/JBOD/GHS、Offline/Online(force)；物理/逻辑/JBOD定位命令。\n逻辑擦除完成；物理擦除、成员盘巡检按确认口径验证启动及停止。'
};
if(edit){for(const [cell,value] of Object.entries(changes))sheet.getRange(cell).values=[[value]];wb.recalculate();}
console.log((await wb.inspect({kind:'table',range:`'${sheet.name}'!F22:H26`,include:'values,formulas',tableMaxRows:5,tableMaxCols:3})).ndjson);
const png=await wb.render({sheetName:sheet.name,range:'F22:H26',scale:1,format:'png'});
await fs.writeFile(`${dir}/${edit?'after':'before'}.png`,new Uint8Array(await png.arrayBuffer()));
if(edit){await fs.writeFile(`${dir}/expected_changes.json`,JSON.stringify(changes,null,2));const output=await SpreadsheetFile.exportXlsx(wb);await output.save(`${dir}/edited_cells.xlsx`);}