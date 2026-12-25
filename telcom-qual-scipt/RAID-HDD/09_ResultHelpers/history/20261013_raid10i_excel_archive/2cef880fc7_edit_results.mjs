import fs from 'node:fs/promises';
import {FileBlob, SpreadsheetFile} from '@oai/artifact-tool';
const source = process.argv[2];
const phase = process.argv[3] ?? 'inspect';
const outDir = 'D:/working2/9月/zcode work space/20261013_raid10i_excel_archive';
const workbook = await SpreadsheetFile.importXlsx(await FileBlob.load(source));
const sheet = workbook.worksheets.getItemAt(0);
console.log((await workbook.inspect({kind:'table',range:`'${sheet.name}'!C1:H4`,include:'values,formulas',tableMaxRows:4,tableMaxCols:6,maxChars:2500})).ndjson);
if (phase === 'inspect' || phase === 'verify') {
  const image = await workbook.render({sheetName:sheet.name,range:'C1:H4',scale:1,format:'png'});
  await fs.writeFile(`${outDir}/${phase === 'verify' ? 'final' : 'before'}.png`,new Uint8Array(await image.arrayBuffer()));
} else if (phase === 'edit') {
  sheet.getRange('G4').copyFrom(sheet.getRange('G3'), 'all');
  sheet.getRange('F3:H4').values = [
    ['1、测试环境搭建\\操作系统安装','P','ctyunos 23.01 3\nReboot/login PASS, 2026-10-13'],
    ['1、测试环境搭建\\iommu配置','P','iommu=pt amd_iommu=on\nReboot/readback PASS, 2026-10-13']
  ];
  workbook.recalculate();
  console.log((await workbook.inspect({kind:'table',range:`'${sheet.name}'!F3:H4`,include:'values,formulas',tableMaxRows:2,tableMaxCols:3,maxChars:1500})).ndjson);
  const image = await workbook.render({sheetName:sheet.name,range:'C1:H4',scale:1,format:'png'});
  await fs.writeFile(`${outDir}/after.png`,new Uint8Array(await image.arrayBuffer()));
  await (await SpreadsheetFile.exportXlsx(workbook)).save(`${outDir}/authored_values.xlsx`);
}
