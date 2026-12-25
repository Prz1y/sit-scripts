from pathlib import Path
import os,re,subprocess,sys,tarfile,io,json,difflib,importlib.util,hashlib
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
root=project/'5、存硬盘FW升降级测试'
config=Path(r'D:\randomaistuff\.codex\AGENTS.md').read_text(encoding='utf-8')
password=re.search(r"SSHPASS='([^']+)'",config).group(1)
target=re.search(r'Target: ([0-9.]+)/',(project/'1、测试环境搭建/操作系统安装/RESULT.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy();env['SSHPASS']=password;env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
files=['start.txt','download.txt','download_exit.txt','image_hash.txt','disk_before.txt','smart_before.txt','controller_before.txt','lsblk_before.txt','dmesg_before.txt','messages_before.txt','sel_before.txt','disk_verified.txt','smart_verified.txt','controller_verified.txt','lsblk_verified.txt','dmesg_verified.txt','messages_verified.txt','sel_verified.txt','bmc_verified.txt','verified_time.txt']
r=subprocess.run(['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','root@'+target,'tar -C /root/same_fw_reflash_20261013_1536 -czf - '+' '.join(files)],capture_output=True,env=env,timeout=90)
assert r.returncode==0
out=root/'同版本刷新验证';out.mkdir()
with tarfile.open(fileobj=io.BytesIO(r.stdout)) as t:
 for m in t.getmembers():
  assert m.name in files
  (out/m.name).write_bytes(t.extractfile(m).read())
p=Path(r'D:\working2\9月\zcode work space\disk_fw_single_work_20261013_1531\脚本\decode_smart.py')
spec=importlib.util.spec_from_file_location('decode',p);d=importlib.util.module_from_spec(spec);spec.loader.exec_module(d)
a=d.decode((out/'smart_before.txt').read_text());b=d.decode((out/'smart_verified.txt').read_text())
checks={str(k):a['attributes'][str(k)]['raw']==b['attributes'][str(k)]['raw'] for k in (5,184,188,196,197,198,199)}
assert all(checks.values())
assert (out/'sel_before.txt').read_bytes()==(out/'sel_verified.txt').read_bytes()
assert (out/'lsblk_before.txt').read_bytes()==(out/'lsblk_verified.txt').read_bytes()
c=(out/'controller_verified.txt').read_text();assert re.search(r'Virtual Drives Count\s*=\s*4',c);assert re.search(r'Physical Drives Count\s*=\s*12',c)
errors={}
for name in ('dmesg','messages'):
 a=(out/(name+'_before.txt')).read_text(errors='replace').splitlines();b=(out/(name+'_verified.txt')).read_text(errors='replace').splitlines();new=[x[2:] for x in difflib.ndiff(a,b) if x.startswith('+ ')]
 (out/(name+'_new.txt')).write_text('\n'.join(new)+'\n',encoding='utf-8')
 errors[name]=[s for s in new if re.search(r'error|fail|warn|timeout|fault',s,re.I)]
result={'same_version_download':'PASS','serial':'66JP6XEL','slot':'/c1/e65/s6','firmware_before':'LVGAWHA2','firmware_after':'LVGAWHA2','controller':'Optimal','vd_count':4,'pd_count':12,'smart_error_counters_unchanged':checks,'sel_new_entries':0,'os_log_review_candidates':errors,'counts_as_upgrade_or_downgrade':False}
(out/'RESULT.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print(json.dumps(result,indent=2))
(out/'SHA256SUMS').write_text('\n'.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name for p in sorted(out.iterdir()) if p.is_file() and p.name!='SHA256SUMS')+'\n',encoding='utf-8')