from pathlib import Path
import os,re,subprocess,tarfile,io,json,difflib,hashlib
root=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\6、驱动测试\存储控制器驱动卸载加载测试')
project=root.parent.parent
config=Path(r'D:\randomaistuff\.codex\AGENTS.md').read_text(encoding='utf-8')
password=re.search(r"SSHPASS='([^']+)'",config).group(1)
target=re.search(r'Target: ([0-9.]+)/',(project/'1、测试环境搭建/操作系统安装/RESULT.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy();env['SSHPASS']=password;env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
r=subprocess.run(['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target,'tar -C /root/ps3stor_reload_20261013_1615 -czf - .'],capture_output=True,env=env,timeout=120)
assert r.returncode==0
work=Path(r'D:\working2\9月\zcode work space\driver_reload_20261013')
(work/'original_capture.tar.gz').write_bytes(r.stdout)
raw=work/'raw';raw.mkdir()
with tarfile.open(fileobj=io.BytesIO(r.stdout)) as t:
 for m in t.getmembers():
  p=Path(m.name);assert not p.is_absolute() and '..' not in p.parts
  if m.isfile():
   dest=raw/p;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(t.extractfile(m).read())
review={}
for before,after,label in [('before','unloaded','unload'),('unloaded','loaded','load')]:
 for log in ('dmesg','messages','sel'):
  a=(raw/before/(log+'.txt')).read_text(errors='replace').splitlines();b=(raw/after/(log+'.txt')).read_text(errors='replace').splitlines()
  added=[x[2:] for x in difflib.ndiff(a,b) if x.startswith('+ ')]
  (raw/(label+'_'+log+'_new.txt')).write_text('\n'.join(added)+'\n',encoding='utf-8')
  matches=[x for x in added if re.search(r'error|fail|warning|warn|timeout|panic|oops|BUG:',x,re.I)]
  review[label+'_'+log]={'added_lines':len(added),'candidates':matches}
priorities=[]
for line in (raw/'kernel_test_window.jsonl').read_text(errors='replace').splitlines():
 try:
  x=json.loads(line)
  if int(x.get('PRIORITY','7'))<=4:priorities.append({'priority':x.get('PRIORITY'),'message':x.get('MESSAGE')})
 except ValueError:pass
review['kernel_warning_or_higher']=priorities
(work/'log_review.json').write_text(json.dumps(review,indent=2),encoding='utf-8')
print(json.dumps(review,indent=2))
print('STATE_CRITERIA='+ (raw/'state_criteria.json').read_text())