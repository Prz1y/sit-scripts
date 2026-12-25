import os,re,subprocess,sys
from pathlib import Path
root=Path(__file__).parent
project=root.parent
remote='/root/disk_fw_hdparm954_20261013_1527'
config=Path(r'D:\randomaistuff\.codex\AGENTS.md').read_text(encoding='utf-8')
password=re.search(r"SSHPASS='([^']+)'",config).group(1)
target=re.search(r'Target: ([0-9.]+)/', (project.parent/'1、测试环境搭建/操作系统安装/RESULT.md').read_text(encoding='utf-8')).group(1)
env=os.environ.copy();env['SSHPASS']=password;env['WSLENV']=env.get('WSLENV','')+':SSHPASS/u'
ssh=['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','-o','ServerAliveInterval=10','-o','ServerAliveCountMax=2','root@'+target]
def call(command,payload=None,timeout=120):
 r=subprocess.run(ssh+[command],input=payload,capture_output=True,env=env,timeout=timeout)
 if r.returncode:
  raise RuntimeError((r.stdout+r.stderr).decode(errors='replace').replace(password,'[redacted]').replace(target,'[target]'))
 return r.stdout
if sys.argv[1]=='deploy':
 for name in ('disk_fw_vendor954_transition.sh','run_vendor954_six.sh'):
  payload=(root/name).read_bytes().replace(b'\r',b'')
  r=subprocess.run(['wsl','--exec','bash','-n'],input=payload,capture_output=True,timeout=20)
  if r.returncode:raise RuntimeError('Local bash -n failed')
 call('mkdir '+remote)
 for name in ('disk_fw_vendor954_transition.sh','run_vendor954_six.sh'):
  call('cat > '+remote+'/'+name,(root/name).read_bytes().replace(b'\r',b''))
 call('cat > '+remote+'/decode_smart.py',(root/'decode_smart.py').read_bytes())
 for version in ('LVGAWHA2','PPGAWD07'):
  name=version+'.fst'
  call('cat > '+remote+'/'+name,(project/'FW'/name).read_bytes(),180)
 command='bash -n '+remote+'/disk_fw_vendor954_transition.sh && bash -n '+remote+'/run_vendor954_six.sh && sha256sum '+remote+'/*.fst && tmux new-session -d -s disk_fw_hdparm954_20261013 bash '+remote+'/run_vendor954_six.sh'
 data=call(command)
 (project/'预检查'/'deployment.txt').write_bytes(data)
 print(data.decode())
 print('DEPLOYED_TMUX=disk_fw_hdparm954_20261013')
elif sys.argv[1]=='status':
 # Do not read live evidence files; only session existence and process identities.
 print(call("tmux has-session -t disk_fw_hdparm954_20261013 2>/dev/null; printf 'SESSION_RC=%s\\n' $?; ps -eo pid,comm,etimes,pcpu | awk '$2 == \"ps3cli\" || $2 == \"bash\" || $2 == \"sleep\" {print}'").decode())
elif sys.argv[1]=='round':
 print(call("ps -C bash -o pid,args --no-headers | awk '$0 ~ /disk_fw_vendor954_transition.sh (downgrade|upgrade)0[123]/ {print $1,$NF}'").decode())
elif sys.argv[1]=='collect':
 # Only collect after the protected session has ended.
 call('if tmux has-session -t disk_fw_hdparm954_20261013 2>/dev/null; then exit 20; fi; test -f '+remote+'/finished.txt')
 raw=call('tar -C '+remote+' -czf - --exclude="*.fst" .',timeout=180)
 (project/'预检查'/'vendor954_evidence.tar.gz').write_bytes(raw)
 print('ARCHIVE_BYTES='+str(len(raw)))
elif sys.argv[1]=='wait':
 print(call('while tmux has-session -t disk_fw_hdparm954_20261013 2>/dev/null; do sleep 15; done; echo SESSION_ENDED',timeout=2400).decode())
