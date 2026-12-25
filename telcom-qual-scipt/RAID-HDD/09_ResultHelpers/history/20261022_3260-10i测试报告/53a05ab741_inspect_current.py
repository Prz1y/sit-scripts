from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
import openpyxl,json,hashlib,collections,os,re
O=Path(__file__).parent;R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');X=R/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
wb=openpyxl.load_workbook(X,data_only=True);s=wb['RAID卡测试用例'];rows=[];g=0;sub=0
for r in range(2,s.max_row+1):
 v=[s.cell(r,c).value for c in range(1,9)]
 if not any(v):continue
 if v[0]:g=int(v[0]);sub=0
 sub+=1;rows.append({'row':r,'group':g,'sub':sub,'values':v})
old=next(iter(json.loads((O.parent/'workbook.json').read_text(encoding='utf-8')).values()))
oldmap={x['row']:x['values'] for x in old};diff=[x for x in rows if x['values']!=oldmap.get(x['row'])]
(O/'workbook_current.json').write_text(json.dumps({'path':str(X),'sha256':hashlib.sha256(X.read_bytes()).hexdigest(),'sheet':s.title,'rows':rows,'changed':diff},ensure_ascii=False,indent=2),encoding='utf-8')
print('COUNTS',collections.Counter(x['values'][6] for x in rows),'ROWS',len(rows))
for x in diff:print('CHANGED',x['row'],json.dumps(x['values'],ensure_ascii=False))
files=[];dirs=[]
for top in R.iterdir():
 if not top.is_dir() or not re.match(r'^\d+、',top.name):continue
 for base,dnames,names in os.walk(top,followlinks=False):
  for dn in list(dnames):
   if dn.lower() in ['node_modules','.git','__pycache__','.venv']:
    dirs.append(str((Path(base)/dn).relative_to(R)));dnames.remove(dn)
  for n in names:
   p=Path(base)/n;files.append({'path':str(p.relative_to(R)),'size':p.stat().st_size,'mtime':p.stat().st_mtime})
(O/'case_files.json').write_text(json.dumps({'files':files,'dependency_dirs':dirs},ensure_ascii=False,indent=2),encoding='utf-8')
print('CASE_FILES',len(files),'DEPENDENCY_DIRS',len(dirs),'EXT',collections.Counter(Path(x['path']).suffix.lower() for x in files))
rx=re.compile(r'用户.{0,5}口径|收敛|智能体|Codex|OpenCode|ZCode|agent|主用例表判定|已确认.{0,4}口径|按.{0,8}指示|待.{0,4}现场|待确认|待补',re.I)
hits=[]
for x in files:
 p=R/x['path']
 if p.suffix.lower() not in ['.md','.txt','.json','.csv','.html'] or x['size']>150000:continue
 try:txt=p.read_text(encoding='utf-8-sig')
 except Exception:continue
 ls=[f'{i}: {line[:350]}' for i,line in enumerate(txt.splitlines(),1) if rx.search(line)]
 if ls:hits.append({'path':x['path'],'hits':ls[:12]})
(O/'process_language_hits.json').write_text(json.dumps(hits,ensure_ascii=False,indent=2),encoding='utf-8')
print('LANGUAGE_HIT_FILES',len(hits))
for x in hits[:28]:print(json.dumps(x,ensure_ascii=False))
archives=[x for x in files if Path(x['path']).suffix.lower() in ['.zip','.gz']]
print('ARCHIVES',len(archives))
for x in archives:print(x['size'],x['path'])
