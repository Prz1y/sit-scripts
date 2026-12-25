import fs from 'node:fs/promises';
import {FileBlob, SpreadsheetFile} from '@oai/artifact-tool';
const project='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i';
const dir='D:/working2/9月/zcode work space/20261013_raid10i_identification'+(process.argv[2]?.startsWith('os-')?'/os_pass_recheck':'');
const workbook=await SpreadsheetFile.importXlsx(await FileBlob.load(`${project}/SAS卡RAID卡测试用例V1.0_20260624.xlsx`));
const sheet=workbook.worksheets.getItemAt(0);
const phase=process.argv[2]??'inspect';
if(phase==='os-edit') {
 sheet.getRange('G7:H7').values=[['P','2 controllers: 3260-10i 4G\n16 GT/s x8; ps3stor 2.9.0.13\nPASS, 2026-10-13']];
 workbook.recalculate();
 await (await SpreadsheetFile.exportXlsx(workbook)).save(`${dir}/authored_values.xlsx`);
}
if(phase==='edit') {
 sheet.getRange('F7:H9').values=[
 ['3、识别测试\\OS下识别测试','Pending','PCIe/driver PASS\nName/count Pending\nSee RESULT.md'],
 ['3、识别测试\\BMC下识别测试','Pending','Pending: certificate\nSee RESULT.md'],
 ['3、识别测试\\BIOS下识别测试','Pending','Pending: BIOS evidence\nSee RESULT.md']
 ];
 workbook.recalculate();
 await (await SpreadsheetFile.exportXlsx(workbook)).save(`${dir}/authored_values.xlsx`);
}
console.log((await workbook.inspect({kind:'table',range:`'${sheet.name}'!A1:H10`,include:'values,formulas',tableMaxRows:10,tableMaxCols:8,maxChars:6500})).ndjson);
const preview=await workbook.render({sheetName:sheet.name,range:'C6:H10',scale:1,format:'png'});
await fs.writeFile(`${dir}/${phase==='inspect'?'before':phase}.png`,new Uint8Array(await preview.arrayBuffer()));
