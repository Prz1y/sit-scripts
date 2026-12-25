import fs from 'node:fs/promises';
import path from 'node:path';
import { FileBlob, SpreadsheetFile } from '@oai/artifact-tool';
const base = process.cwd();
const out = path.join(base, 'outputs/20261015_host85_用例更新');
const input = path.join(base, 'SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const workbook = await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const sheet = workbook.worksheets.getItem('RAID卡测试用例');
const writeImage = async (name) => {
  const image = await workbook.render({sheetName: sheet.name, range:'F40:H45', scale:1, format:'png'});
  await fs.writeFile(path.join(out,name),new Uint8Array(await image.arrayBuffer()));
};
if (process.argv.includes('--inspect')) {
  console.log((await workbook.inspect({kind:'table',range:'RAID卡测试用例!F40:H45',include:'values,formulas',tableMaxRows:6,tableMaxCols:3,maxChars:2500})).ndjson);
  await writeImage('before.png');
} else {
  const changes = {
    F40:'15、foreign盘导入\\20261015_host85', G40:'P',
    H40:'host85，2026-10-15\n插回后经 set good 显露 foreign，CLI 导入成功。\n原 RAID1 恢复 Optl，两成员 Online。',
    F41:'16、硬盘巡读测试\\20261015_host85', G41:'P',
    H41:'host85，2026-10-15\n巡读启动、进度查询成功，完成轮数由 2 增至 3。\n完成事件：0x00002758，Patrol Read completed。',
    F42:'17、虚拟盘一致性校验测试\\20261015_host85', G42:'P',
    H42:'host85，2026-10-15\n一致性校验启动及进度查询成功。\n完成事件：0x00002756，Consistency Check done。',
    F43:'18、虚拟盘快速初始化测试\\20261015_host85', G43:'P',
    H43:'host85，2026-10-15\n不带 full 执行快速初始化，启动及进度查询成功。\n完成事件：0x00002751，Initialization completed。',
    H44:'Pending：缺少带 PFA 标记的测试盘。\n健康盘 PFA=N，未判定通过。\n2026-10-15',
    F45:'20、日志收集\\20261015_host85', G45:'P',
    H45:'host85，2026-10-15\nevents、termlog、smartlog 收集成功。\nsnapshot、phyerror 收集成功。\n导出文件非空，SHA-256 校验通过。'
  };
  for(const [cell,value] of Object.entries(changes)) sheet.getRange(cell).values=[[value]];
  workbook.recalculate();
  console.log((await workbook.inspect({kind:'table',range:'RAID卡测试用例!F40:H45',include:'values,formulas',tableMaxRows:6,tableMaxCols:3,maxChars:4000})).ndjson);
  await writeImage('after.png');
  const xlsx=await SpreadsheetFile.exportXlsx(workbook);
  await xlsx.save(path.join(out,'staged.xlsx'));
  await fs.writeFile(path.join(out,'changes.json'),JSON.stringify(changes,null,2),'utf8');
}
