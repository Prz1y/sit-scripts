import fs from 'node:fs/promises';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir='D:/working2/9月/zcode work space/redfish10i_bbu_20261014';
const file='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i/SAS卡RAID卡测试用例V1.0_20260624.xlsx';
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(file));
const sheet=wb.worksheets.getItemAt(0);
const edit=process.argv.includes('--edit');
if(edit){
 sheet.getRange('G70:G71').values=[['P'],['P']];
 sheet.getRange('H70').values=[['CapacitanceName="\\u0014BU-C01"（两张10i卡）\n首字符U+0014为控制字符，字段有值，格式异常\nState=Enabled；2026-10-14复测']];
 sheet.getRange('H71').values=[['CapacitanceStatus.Health=OK（两张10i卡）\nState=Enabled；2026-10-14复测']];
 wb.recalculate();
}
console.log((await wb.inspect({kind:'table',range:`'${sheet.name}'!C70:H71`,include:'values,formulas',tableMaxRows:2,tableMaxCols:6})).ndjson);
const preview=await wb.render({sheetName:sheet.name,range:'C70:H71',scale:1,format:'png'});
await fs.writeFile(`${dir}/${edit?'after':'before'}.png`,new Uint8Array(await preview.arrayBuffer()));
if(edit){const output=await SpreadsheetFile.exportXlsx(wb);await output.save(`${dir}/edited_cells.xlsx`);}