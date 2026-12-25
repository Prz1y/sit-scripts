import { fileURLToPath } from 'node:url';
import fs from 'node:fs/promises';
import path from 'node:path';
import { FileBlob, SpreadsheetFile } from '@oai/artifact-tool';
const work = path.dirname(fileURLToPath(import.meta.url));
const plan = JSON.parse(await fs.readFile(path.join(work, 'edit_plan.json'), 'utf8'));
const mode = process.argv[2] || 'baseline';
const wb = await SpreadsheetFile.importXlsx(await FileBlob.load(mode === 'verify' ? plan.target : plan.source));
const sheet = wb.worksheets.getItem(plan.sheet);
await fs.mkdir(plan.output_dir, {recursive:true});
if (mode === 'edit') {
  for (const [addr,value] of Object.entries(plan.changes)) sheet.getRange(addr).values = [[value]];
  sheet.getRange('A48:H48').format.rowHeight = plan.row_height['48'];
  wb.recalculate();
}
const report = await wb.inspect({kind:'table',range:`${plan.sheet}!D47:H49`,include:'values,formulas',tableMaxRows:3,tableMaxCols:5,maxChars:3500});
console.log(report.ndjson);
const img = await wb.render({sheetName:plan.sheet,range:'D47:H49',scale:1,format:'png'});
await fs.writeFile(path.join(plan.output_dir, `${mode}.png`), new Uint8Array(await img.arrayBuffer()));
if (mode === 'edit') {
  const errors = await wb.inspect({kind:'match',searchTerm:'#REF!|#DIV/0!|#VALUE!|#NAME\\?|#N/A|#NUM!|#NULL!|#SPILL!|#CALC!',options:{useRegex:true,maxResults:20},maxChars:2000});
  console.log(errors.ndjson);
  const out = await SpreadsheetFile.exportXlsx(wb);
  await out.save(path.join(plan.output_dir,'artifact_edited.xlsx'));
}
console.log(`RENDER=${path.join(plan.output_dir, `${mode}.png`)}`);