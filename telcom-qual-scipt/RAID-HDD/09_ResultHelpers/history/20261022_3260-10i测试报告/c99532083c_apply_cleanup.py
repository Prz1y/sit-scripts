from pathlib import Path
from zipfile import ZipFile
from datetime import datetime,timezone,timedelta
import json,hashlib,shutil
O=Path(__file__).parent;plan=json.loads((O/'cleanup_plan.json').read_text(encoding='utf-8'));R=Path(plan['root']).resolve();B=Path(plan['recovery']).resolve();assert not B.is_relative_to(R)
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
changes=plan['changes'];backup_rows=[]
# Freeze the affected set and verify every recoverable copy before changing any source.
for c in changes:
 p=Path(c['path']).resolve();assert p.is_relative_to(R)
 if c['action']=='create':assert not p.exists();continue
 assert p.exists() and sha(p)==c['sha256'],f'changed since planning: {p}'
 dest=B/'编号用例目录'/c['relative'];dest.parent.mkdir(parents=True,exist_ok=True)
 if dest.exists():assert sha(dest)==c['sha256']
 else:shutil.copy2(p,dest)
 assert sha(dest)==c['sha256'];backup_rows.append({'source':str(p),'backup':str(dest),'sha256':c['sha256'],'bytes':c['bytes']})
delivery=O.parent.parent/'交付'
for p in delivery.rglob('*'):
 if not p.is_file():continue
 d=B/'原报告交付'/p.relative_to(delivery);d.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,d);assert sha(p)==sha(d)
 backup_rows.append({'source':str(p),'backup':str(d),'sha256':sha(d),'bytes':d.stat().st_size})
(O/'recovery_manifest.json').write_text(json.dumps(backup_rows,ensure_ascii=False,indent=2),encoding='utf-8')
for c in changes:
 p=Path(c['path']).resolve();assert p.is_relative_to(R)
 if c['action']!='create':assert sha(p)==c['sha256'],f'concurrent edit: {p}'
 if c['action']=='quarantine':p.unlink()
 elif c['action'] in ['rewrite','create']:
  p.parent.mkdir(parents=True,exist_ok=True);p.write_text(c['text'],encoding='utf-8');assert p.read_text(encoding='utf-8')==c['text']
 elif c['action']=='replace_archive':
  staged=Path(c['staged'])
  with ZipFile(staged) as new,ZipFile(B/'编号用例目录'/c['relative']) as old:
   assert new.testzip() is None
   for n in new.namelist():assert new.read(n)==old.read(n),(p,n)
  shutil.copy2(staged,p);assert sha(p)==sha(staged)
 c['final_sha256']=sha(p) if p.exists() else None
# Remove only empty helper directories, using explicit checked absolute paths.
parents=set()
for c in changes:
 p=Path(c['path']).parent
 while p!=R and p.is_relative_to(R):
  if any(a in p.parts for a in ['脚本','预检查','compiled_script_cache','__pycache__']):parents.add(p)
  p=p.parent
for p in sorted(parents,key=lambda p:len(p.parts),reverse=True):
 assert p.resolve().is_relative_to(R)
 if not any(p.iterdir()):p.rmdir()
plan['executed_at']=datetime.now(timezone(timedelta(hours=8))).isoformat();plan['backup_files']=len(backup_rows)
(O/'cleanup_executed.json').write_text(json.dumps(plan,ensure_ascii=False,indent=2),encoding='utf-8')
print('DONE',len(changes),'RECOVERY_FILES',len(backup_rows),'RECOVERY',B)
