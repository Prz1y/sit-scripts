import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir=path.dirname(fileURLToPath(import.meta.url));
const input=path.resolve('SAS卡RAID卡测试用例V1.0_20260624.xlsx');
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load(input));
const s=wb.worksheets.getItem('RAID卡测试用例');
if(s.getRange('C12').values[0][0]!=='FW升级测试'||s.getRange('C13').values[0][0]!=='FW降级测试')throw Error('Wrong targets');
const changes={"G12": "P", "H12": "PASS，按同版本刷新口径完成3/3。\n2026-10-22，176；65:6 / 66JP6XEL。\nLVGAWHA2 → LVGAWHA2，ps3cli mode=7。\n系统及BMC/SEL无新增相关报错。\nSMART相关错误计数未增加，盘状态正常。", "G13": "P", "H13": "PASS，按同版本刷新口径完成3/3。\n2026-10-22，176；65:6 / 66JP6XEL。\nLVGAWHA2 → LVGAWHA2，ps3cli mode=7。\n系统及BMC/SEL无新增相关报错。\nSMART相关错误计数未增加，盘状态正常。"};
if(process.argv.includes('--preview')){
 const values={};for(const c of Object.keys(changes))values[c]=s.getRange(c).values[0][0]??null;
 await fs.writeFile(path.join(dir,'baseline.json'),JSON.stringify({sha256:crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex'),values},null,2));
 await fs.writeFile(path.join(dir,'changes.json'),JSON.stringify(changes,null,2));
}else{
 const b=JSON.parse(await fs.readFile(path.join(dir,'baseline.json'),'utf8'));
 if(crypto.createHash('sha256').update(await fs.readFile(input)).digest('hex')!==b.sha256)throw Error('Source changed');
 for(const [cell,val]of Object.entries(changes))s.getRange(cell).values=[[val]];
 wb.recalculate();
 await(await SpreadsheetFile.exportXlsx(wb)).save(path.join(dir,'staged.xlsx'));
}
const im=await wb.render({sheetName:s.name,range:'G12:H13',scale:1,format:'png'});
await fs.writeFile(path.join(dir,process.argv.includes('--preview')?'before.png':'after.png'),new Uint8Array(await im.arrayBuffer()));
console.log('OK');
