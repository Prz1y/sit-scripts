from pathlib import Path
import tarfile,hashlib,shutil,json,re,difflib,zipfile
root=Path(__file__).parent.parent
archive=root/'预检查'/'remote_evidence.tar.gz'
evidence=root/'预检查'/'completed_run'
evidence.mkdir(exist_ok=True)
with tarfile.open(archive) as t:
 for m in t.getmembers():
  relative=Path(m.name)
  if relative.is_absolute() or '..' in relative.parts:raise RuntimeError('Unsafe archive path')
  if m.isfile():
   dest=evidence/relative;dest.parent.mkdir(parents=True,exist_ok=True)
   with t.extractfile(m) as src,dest.open('wb') as dst:shutil.copyfileobj(src,dst)
summary=[]
for direction,folder in [('downgrade','FW降级测试'),('upgrade','FW升级测试')]:
 dest=root/folder
 for n in range(1,4):
  label=direction+f'{n:02d}';src=evidence/label
  if not src.exists():continue
  final=dest/label
  if final.exists():raise RuntimeError('Evidence destination exists: '+str(final))
  shutil.copytree(src,final)
  entry={'round':label,'files':len(list(final.glob('*'))),'result':(final/'result.txt').read_text() if (final/'result.txt').exists() else 'Incomplete transition'}
  candidates={}
  for log in ('dmesg','messages','sel'):
   a=final/(log+'_before.txt');b=final/(log+'_after.txt')
   if not a.exists() or not b.exists():continue
   before=a.read_text(errors='replace').splitlines();after=b.read_text(errors='replace').splitlines()
   added=[x[2:] for x in difflib.ndiff(before,after) if x.startswith('+ ')]
   (final/(log+'_new.txt')).write_text('\n'.join(added)+'\n',encoding='utf-8')
   candidates[log]=[x for x in added if re.search(r'error|fail|warn|timeout|reset|abort|fault|offline|degrad',x,re.I)]
  entry['review_candidates']=candidates
  summary.append(entry)
(root/'预检查'/'review_candidates.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(summary,ensure_ascii=False,indent=2))
print('RUNNER_EXIT='+ (evidence/'runner_exit.txt').read_text().strip())
print('COMPLETION='+((evidence/'completion.txt').read_text() if (evidence/'completion.txt').exists() else 'not present'))