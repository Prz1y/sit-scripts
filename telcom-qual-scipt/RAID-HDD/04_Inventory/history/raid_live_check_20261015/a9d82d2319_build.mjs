import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { FileBlob, SpreadsheetFile, Workbook } from '@oai/artifact-tool';
const base=path.dirname(fileURLToPath(import.meta.url));
const project='D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i';
const input=path.join(project,'SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const plans=JSON.parse(await fs.readFile(path.join(base,'classification_plan.json'),'utf8'));
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
if(process.argv[2]==='preview'){
  const preview=await wb.render({sheetName:'RAID卡测试用例',range:'D52:H56',scale:1,format:'png'});
  await fs.writeFile(path.join(base,'before.png'),new Uint8Array(await preview.arrayBuffer()));
  console.log((await wb.inspect({kind:'table',range:'RAID卡测试用例!D52:H56',tableMaxRows:5,tableMaxCols:5,maxChars:2000})).ndjson);
}else{
  const sheet=wb.worksheets.getItem('RAID卡测试用例');
  for(const p of plans){
    sheet.getRange(`F${p.row}:H${p.row}`).values=[[p.relative,'P',null]];
    const report=Workbook.create();
    const data=report.worksheets.add('性能数据');
    data.showGridLines=false;
    data.getRange('A1:K1').merge();
    data.getRange('A1').values=[[p.mode+' 性能测试结果']];
    data.getRange('A2:K2').merge();
    data.getRange('A2').values=[['176；四VD并发；'+p.disk+'；24/24完成，fio错误0；PASS']];
    data.getRange('A4:K4').values=[p.headers];
    data.getRange('A5:K28').values=p.values;
    data.getRange('A1:K28').format.font={name:'Microsoft YaHei',size:10};
    data.getRange('A1:K1').format.font={name:'Microsoft YaHei',size:14,bold:true};
    data.getRange('A4:K4').format={fill:'#E7E6E6',font:{name:'Microsoft YaHei',size:10,bold:true},rowHeight:30};
    data.getRange('A1:K28').format.columnWidth=16;
    data.getRange('A1:K28').format.rowHeight=23;
    data.getRange('F5:F28').setNumberFormat('0.0');
    data.getRange('G5:K28').setNumberFormat('0.000');
    data.freezePanes.freezeRows(4);
    report.recalculate();
    const exported=await SpreadsheetFile.exportXlsx(report);
    await exported.save(path.join(p.folder,'性能测试结果.xlsx'));
    const image=await report.render({sheetName:'性能数据',range:'A1:K12',scale:1,format:'png'});
    await fs.writeFile(path.join(base,p.mode+'_report.png'),new Uint8Array(await image.arrayBuffer()));
  }
  wb.recalculate();
  const exported=await SpreadsheetFile.exportXlsx(wb);
  await exported.save(path.join(base,'case_values_staged.xlsx'));
  const preview=await wb.render({sheetName:'RAID卡测试用例',range:'D52:H56',scale:1,format:'png'});
  await fs.writeFile(path.join(base,'after_staged.png'),new Uint8Array(await preview.arrayBuffer()));
  console.log((await wb.inspect({kind:'table',range:'RAID卡测试用例!F53:H56',tableMaxRows:4,tableMaxCols:3,maxChars:2500})).ndjson);
}
