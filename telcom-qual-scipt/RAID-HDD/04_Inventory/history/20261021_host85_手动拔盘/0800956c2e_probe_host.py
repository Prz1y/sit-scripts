import os
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path

root = Path(__file__).resolve().parent
host = sys.argv[1]
assert host in ['10.8.149.176', '10.8.149.85']
password = re.search(r"SSHPASS='([^']+)'", Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')).group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
ssh = ['wsl', '--exec', '/usr/bin/sshpass', '-e', '/usr/bin/ssh',
       '-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes',
       '-o','ServerAliveInterval=10','-o','ServerAliveCountMax=2','root@'+host,'bash -s']
script = r'''set -u
export LC_ALL=C
date -Is
echo SYSTEM_SERIAL
dmidecode -s system-serial-number
echo ACTIVE_TEST_PROCESSES
if ps -eo pid,comm,args | awk '$2 ~ /^(fio|dd|badblocks|stressapptest|memtester|vdbench)$/ {print;found=1} END{exit !found}'; then
  echo STOP_ACTIVE_WORKLOAD
  exit 42
fi
echo TMUX_SESSIONS
tmux ls 2>&1 || true
echo 'COMMAND: ps3cli /call show'
ps3cli /call show
echo 'COMMAND: findmnt -rn -o SOURCE,TARGET'
findmnt -rn -o SOURCE,TARGET
echo 'COMMAND: lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN'
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
echo 'COMMAND: df -B1 /home /root'
df -B1 /home /root
'''
if len(sys.argv)>2:
    script=Path(sys.argv[2]).read_text(encoding='utf-8')
payload=script.replace('\r','').encode()
check=subprocess.run(['wsl','--exec','bash','-n'],input=payload,capture_output=True,timeout=20)
assert check.returncode==0,check.stderr.decode(errors='replace')
r=subprocess.run(ssh,input=payload,capture_output=True,env=env,timeout=100)
assert password.encode() not in r.stdout+r.stderr
prefix=root/(host.rsplit('.',1)[1]+'_'+datetime.now().strftime('%Y%m%d_%H%M%S'))
prefix.with_suffix('.sh').write_bytes(payload)
prefix.with_suffix('.txt').write_bytes(r.stdout)
prefix.with_suffix('.stderr.txt').write_bytes(r.stderr)
prefix.with_suffix('.exit.txt').write_text(str(r.returncode),encoding='utf-8')
print('HOST='+host+' EXIT='+str(r.returncode)+' OUTPUT='+str(prefix.with_suffix('.txt')))
if len(r.stdout)<5000:print(r.stdout.decode(errors='replace'))
raise SystemExit(r.returncode)
