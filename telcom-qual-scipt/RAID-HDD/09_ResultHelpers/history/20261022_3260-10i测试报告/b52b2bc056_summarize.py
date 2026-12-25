from pathlib import Path
import json,collections
O=Path(__file__).parent
rows=next(iter(json.loads((O/'workbook.json').read_text(encoding='utf-8')).values()))
for x in rows:
 v=x['values']; print(x['row'],json.dumps(v[:3]+v[5:],ensure_ascii=False))
files=json.loads((O/'files.json').read_text(encoding='utf-8'))
sel=[x for x in files if not any(k in x['path'].lower() for k in ['node_modules','backup','备份','历史','__pycache__'])]
(O/'evidence_files.txt').write_text('\n'.join(f"{x['size']:>10} {x['path']}" for x in sel),encoding='utf-8')
print('FILTERED',len(sel),sum(x['size'] for x in sel))
