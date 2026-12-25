import fs from 'node:fs/promises';
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const dir='D:/working2/9月/zcode work space/20261102_768T_reuse_tests';
const wb=await SpreadsheetFile.importXlsx(await FileBlob.load('D:/working2/9月/中国电信天翼云海光JDM项目CTC NVMe硬盘兼容性测试/7.68T/天翼云SSD&HDD测试用例7.68T_V1.7_20251125.xlsx'));
for(const [range,name] of [['H89:I95','tools'],['H99:I99','driver'],['H116:I116','erase'],['H127:I127','reboot'],['H133:I135','performance'],['H87:I87','power']]){
 const blob=await wb.render({sheetName:'SSD测试项',range,scale:1,format:'png'});
 await fs.writeFile(`${dir}/final_${name}.png`,new Uint8Array(await blob.arrayBuffer()));
}
console.log((await wb.inspect({kind:'match',searchTerm:'#REF!|#DIV/0!|#VALUE!|#NAME\\?',options:{useRegex:true,maxResults:20},maxChars:1000})).ndjson);
console.log('Affected case ranges rendered.');
