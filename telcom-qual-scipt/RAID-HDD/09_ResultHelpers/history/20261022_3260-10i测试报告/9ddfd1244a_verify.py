from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
from datetime import datetime,timezone,timedelta
import json,hashlib,re,sys
sys.path.insert(0,str(Path(__file__).parent.parent));from cfb import extract_zip
O=Path(__file__).parent;BASE=O.parent.parent;R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');D=O/'delivery_staged';P=next(D.glob('*.docx'));sha=lambda b:hashlib.sha256(b).hexdigest();snap=json.loads((O/'workbook_current_20261023.json').read_text(encoding='utf-8'));assert sha(Path(snap['path']).read_bytes())==snap['sha256'],'Excel changed'
packages={x['package']:x for x in json.loads((O/'packages.json').read_text(encoding='utf-8'))};expected={x['sha256']:n for n,x in packages.items()};got=[]
with ZipFile(P) as z:
 assert z.testzip() is None
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};root=E.fromstring(z.read('word/document.xml'));body=root.find('w:body',ns);texts=[''.join(p.xpath('.//w:t/text()',namespaces=ns)) for p in body];txt='\n'.join(texts)
 assert txt.count('测试结果：PASS')==62
 heads={re.match(r'^(\d+\.\d+)\s',s).group(1) for s in texts if re.match(r'^(\d+\.\d+)\s',s)};required={f"{x['group']}.{x['sub']}" for x in snap['rows'] if x['values'][6]=='P'};assert heads==required,(heads^required)
 assert not re.search(r'codex|opencode|zcode|智能体|用户.{0,8}口径|收敛|按用户|按操作员|主表判定|未填写|N/A',txt,re.I)
 assert all(s in txt for s in ['62项','95分27秒','9分03秒','6分07秒','288/288','10.000GB','20:26','版本 V1.2','20:36:11–22:48:51'])
 for n in z.namelist():
  if n.startswith('word/embeddings/'):
   b=extract_zip(z.read(n));h=sha(b);assert h in expected;got.append(expected[h])
 assert len(got)==len(set(got))==22
 backup=BASE/'恢复副本_20261022_清理前'/'原报告交付'/P.name
 with ZipFile(backup) as old:
  for n in ['word/styles.xml','word/settings.xml','word/numbering.xml','word/fontTable.xml','word/theme/theme1.xml']:
   if n in old.namelist():assert z.read(n)==old.read(n),n
  oldroot=E.fromstring(old.read('word/document.xml'));a=root.find('.//w:sectPr',ns);b=oldroot.find('.//w:sectPr',ns);assert E.tostring(a)==E.tostring(b)
cache={n:ZipFile(D/'测试结果附件'/n) for n in packages}
for n,z in cache.items():
 assert z.testzip() is None;assert sha((D/'测试结果附件'/n).read_bytes())==packages[n]['sha256']
 for info in z.infolist():
  assert not re.search(r'\.md$|\.py$|\.sh$|\.mjs$|node_modules|result\.(json|txt)|review|criteria|verdict|readme|审计|判定|用户.{0,8}口径|收敛',info.filename,re.I),(n,info.filename)
  if Path(info.filename).suffix.lower() in ['.txt','.json','.jsonl','.log','.csv','.fio','.conf']:
   b=z.read(info.filename)
   assert not re.search(rb'codex|opencode|zcode|X-Auth-Token|Authorization:\s*(Basic|Bearer)',b,re.I),(n,info.filename)
   assert not re.search(r'用户.{0,8}口径|收敛|智能体',b.decode('utf-8',errors='replace')),(n,info.filename)
ledger=json.loads((O/'package_ledger.json').read_text(encoding='utf-8'));oldcache={};verified=0
for x in ledger:
 b=cache[x['package']].read(x['member']);assert sha(b)==x['sha256']
 if '::' in x['source']:
  p,n=x['source'].split('::',1)
  if p not in oldcache:oldcache[p]=ZipFile(p)
  assert b==oldcache[p].read(n)
 else:assert b==Path(x['source']).read_bytes()
 verified+=1
for z in [*cache.values(),*oldcache.values()]:z.close()
plan=json.loads((O/'cleanup_executed.json').read_text(encoding='utf-8'));recovery=json.loads((O/'recovery_manifest.json').read_text(encoding='utf-8'))
for x in recovery:assert sha(Path(x['backup']).read_bytes())==x['sha256']
for c in plan['changes']:
 p=Path(c['path'])
 if c['action']=='quarantine':assert not p.exists(),p
 else:assert sha(p.read_bytes())==c['final_sha256'],p
resume=json.loads((O/'resume_cleanup.json').read_text(encoding='utf-8'))
for x in resume['changes']:
 assert sha(Path(x['backup']).read_bytes())==x['sha256']
 if x['action']=='quarantine':assert not Path(x['source']).exists()
 else:assert sha(Path(x['source']).read_bytes())==resume['final_record_sha256']
res={'time':datetime.now(timezone(timedelta(hours=8))).isoformat(),'report':str(P),'sha256':sha(P.read_bytes()),'cases':62,'packages':22,'package_members':verified,'recovery_files':len(recovery)+len(resume['changes']),'cleanup_actions':len(plan['changes'])+len(resume['changes']),'source_excel_sha256':snap['sha256'],'embedded_roundtrip':got,'text_scan':'passed','zip_crc':'passed','source_bytes':'passed','visual':'pending'}
(O/'verification.json').write_text(json.dumps(res,ensure_ascii=False,indent=2),encoding='utf-8');print(json.dumps(res,ensure_ascii=False))
