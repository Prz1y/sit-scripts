import os
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path

root = Path(__file__).resolve().parent
secret = Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')
password = re.search(r"SSHPASS='([^']+)'", secret).group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
script = r'''set -u
export LC_ALL=C
date -Is
printf '\nSYSTEM_SERIAL\n'
dmidecode -s system-serial-number
printf '\nUPTIME\n'
uptime
printf '\nACTIVE_TEST_PROCESSES\n'
ps -eo pid,ppid,etimes,comm,args | awk '$4 ~ /^(fio|dd|badblocks|memtester|stressapptest|ps3cli|stress-ng|vdbench)$/ {print;found=1} END{if(!found)print "NONE"}'
printf '\nTMUX_SESSIONS\n'
tmux ls 2>&1 || true
printf '\nTMUX_PANES\n'
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command} #{pane_dead}' 2>&1 || true
if ps -eo comm | awk '$1 ~ /^(fio|dd|badblocks|memtester|stressapptest|stress-ng|vdbench)$/ {found=1} END{exit !found}'; then
  echo ACTIVE_WORKLOAD_STOP_PRECHECK
  exit 0
fi
printf '\nCONTROLLER_STATUS\n'
ps3cli /call show
printf '\nSUPERCAP_STATUS\n'
ps3cli /c1 /bbu show all
printf '\nBACKGROUND_OPERATIONS\n'
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 show patrolread
'''
payload = Path(sys.argv[1]).read_bytes().replace(b'\r', b'') if len(sys.argv) > 1 else script.encode()
syntax = subprocess.run(['wsl', '--exec', 'bash', '-n'], input=payload, capture_output=True, timeout=20)
assert syntax.returncode == 0, syntax.stderr.decode(errors='replace')
command = ['wsl', '--exec', '/usr/bin/sshpass', '-e', '/usr/bin/ssh',
           '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=yes',
           '-o', 'ServerAliveInterval=10', '-o', 'ServerAliveCountMax=2',
           'root@10.8.149.176', 'bash -s']
result = subprocess.run(command, input=payload, capture_output=True, env=env, timeout=80)
assert password.encode() not in result.stdout + result.stderr
stamp = datetime.now().strftime('%Y%m%d_%H%M%S')
base = root / ('host176_readonly_' + stamp)
base.with_suffix('.sh').write_bytes(payload)
base.with_suffix('.txt').write_bytes(result.stdout)
base.with_suffix('.stderr.txt').write_bytes(result.stderr)
base.with_suffix('.exit.txt').write_text(str(result.returncode), encoding='utf-8')
print(result.stdout.decode(errors='replace'))
print(result.stderr.decode(errors='replace'))
print('SSH_EXIT_CODE=' + str(result.returncode))
print('EVIDENCE=' + str(base.with_suffix('.txt')))
