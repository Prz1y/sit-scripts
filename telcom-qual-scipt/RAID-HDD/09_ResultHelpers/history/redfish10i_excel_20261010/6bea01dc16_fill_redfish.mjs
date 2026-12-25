import fs from 'node:fs/promises';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const root='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i';
const task='D:/working2/9月/zcode work space/redfish10i_excel_20261010';
const report=JSON.parse(await fs.readFile('D:/working2/9月/zcode work space/redfish10i_20261010/classified_20261010_151439/results.json','utf8'));
const fields=['Manufacturer','SerialNumber','Model','FirmwareVersion','RAIDName','ControllerName','Size','BBUModel','BBUHealth','Health'];
const notes={
 Manufacturer:'Linkdata（两张10i卡）',
 SerialNumber:[...new Set(report.results.filter(x=>x.field==='SerialNumber').flatMap(x=>x.direct.map(e=>e.value)))].join('\n'),
 Model:'RAID_ROC3250（CardModel：3260-10i 4G）',
 FirmwareVersion:'2.7.0.22（两张10i卡）',
 RAIDName:'对应字段：Volumes[].Name\nLogicalDrive0–3',
 ControllerName:'对应字段：StorageControllers[].Name\nRAID Card0 Controller / RAID Card1 Controller',
 Size:'对应字段：CapacityBytes（字节）\n47998407016448 / 23999203508224\n71997610524672 / 47998407016448',
 BBUModel:'CapacitanceName为空\nState=Absent；电容缺失，待验证',
 BBUHealth:'CapacitanceStatus.Health=null\nState=Absent；电容缺失，待验证',
 Health:'两张控制器及4个逻辑卷：OK'
};
const matrix=fields.map(f=>['27、redfish 功能测试\\'+f,['BBUModel','BBUHealth'].includes(f)?'Pending':'P',notes[f]]);
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(root+'/SAS卡RAID卡测试用例V1.0_20260624.xlsx'));
const sh=wb.worksheets.getItem('RAID卡测试用例');
sh.getRange('F63:H72').values=matrix;
sh.getRange('F63:F72').format.wrapText=true;
sh.getRange('H63:H72').format.wrapText=true;
for(let r=63;r<=72;r++) sh.getRange('F'+r+':H'+r).format.rowHeight=r===69?72:54;
wb.recalculate();
await (await SpreadsheetFile.exportXlsx(wb)).save(task+'/stage.xlsx');
const preview=await wb.render({sheetName:'RAID卡测试用例',range:'C63:H72',scale:1.3,format:'png'});
await fs.writeFile(task+'/preview.png',new Uint8Array(await preview.arrayBuffer()));
await fs.writeFile(task+'/cells.json',JSON.stringify(Object.fromEntries(matrix.flatMap((row,i)=>row.map((v,j)=>['FGH'[j]+(63+i),v]))),null,2));
console.log('Filled 10 subitems: 8 P, 2 Pending.');
