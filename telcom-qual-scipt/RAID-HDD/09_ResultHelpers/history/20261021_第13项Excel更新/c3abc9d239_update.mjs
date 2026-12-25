import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import {FileBlob, SpreadsheetFile} from '@oai/artifact-tool';

const out=path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/,'$1'));
const dir=path.resolve(decodeURIComponent(out));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const bytes=await fs.readFile(input);
const hash=crypto.createHash('sha256').update(bytes).digest('hex');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const sheet=wb.worksheets.getItem('RAID卡测试用例');
if(sheet.getRange('C37').values[0][0]!=='测试环境准备与配置' || sheet.getRange('C38').values[0][0]!=='验证超级电容掉电保护功能')throw Error('Unexpected case rows');
const changes={
 F37:'13、超级电容掉电保护测试\\测试环境准备与配置\n20261021_跨卡对照',
 G37:'P',
 H37:'PASS，2026-10-21。\nA：176，BBU-C01 Optimal。\nB：85，控制器正常；环境通过。',
 F38:'13、超级电容掉电保护测试\\验证超级电容掉电保护功能\n20261021_跨卡对照',
 G38:'P',
 H38:'PASS，2026-10-21，完整双卡验证。\n16 GiB；WB，pdcache Off，AutoBGI Off。\n卡 B 导入成功，MD5 不一致：\nin_2：8b4ca4e856e34d537cc31b600392bc3e\nout_2：9cebb159489453e08965a086fcd4efd3\n卡 A 下电至少 30 秒，留存单盘恢复，\nin_1 与 out_1 MD5 一致：\n8b4ca4e856e34d537cc31b600392bc3e\n两盘归位，RAID1 重建至 Optl。\n刷新周期恢复 4 秒，B 热备恢复 GHS。\n原阵列配置比对一致，现场恢复完成。'
};
if(process.argv.includes('--preview')){
 const values={};for(const c of Object.keys(changes))values[c]=sheet.getRange(c).values[0][0]??null;
 await fs.writeFile(path.join(dir,'baseline.json'),JSON.stringify({sha256:hash,values},null,2));
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
 const image=await wb.render({sheetName:sheet.name,range:'F37:H38',scale:1,format:'png'});
 await fs.writeFile(path.join(dir,'before.png'),new Uint8Array(await image.arrayBuffer()));
 console.log('PREVIEW_SAVED');
}else{
 const baseline=JSON.parse(await fs.readFile(path.join(dir,'baseline.json'),'utf8'));
 if(hash!==baseline.sha256)throw Error('Workbook changed since preview');
 for(const [cell,value]of Object.entries(changes))sheet.getRange(cell).values=[[value]];
 wb.recalculate();
 const check=await wb.inspect({kind:'table',range:'RAID卡测试用例!F37:H38',include:'values,formulas',tableMaxRows:2,tableMaxCols:3,maxChars:5000});
 await fs.writeFile(path.join(dir,'inspection.ndjson'),check.ndjson);
 const image=await wb.render({sheetName:sheet.name,range:'F37:H38',scale:1,format:'png'});
 await fs.writeFile(path.join(dir,'after.png'),new Uint8Array(await image.arrayBuffer()));
 const xlsx=await SpreadsheetFile.exportXlsx(wb);await xlsx.save(path.join(dir,'staged.xlsx'));
 console.log('STAGED_XLSX_SAVED');
}
