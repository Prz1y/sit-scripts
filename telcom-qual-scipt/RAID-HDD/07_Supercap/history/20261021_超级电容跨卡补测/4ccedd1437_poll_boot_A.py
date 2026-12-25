import os
import re
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

root = Path(__file__).resolve().parent
password = re.search(r"SSHPASS='([^']+)'", Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')).group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
command = ['wsl', '--exec', '/usr/bin/sshpass', '-e', '/usr/bin/ssh',
           '-o', 'ConnectTimeout=6', '-o', 'ConnectionAttempts=1',
           '-o', 'StrictHostKeyChecking=yes', '-o', 'ServerAliveInterval=5',
           '-o', 'ServerAliveCountMax=1', 'root@10.8.149.176',
           'printf SSH_READY; cat /proc/sys/kernel/random/boot_id']
stamp = datetime.now().strftime('%Y%m%d_%H%M%S')
with (root/('boot_poll_'+stamp+'.txt')).open('x',encoding='utf-8') as log:
    for attempt in range(1,41):
        try:
            result = subprocess.run(command,capture_output=True,env=env,timeout=18)
            ready = result.returncode == 0 and b'SSH_READY' in result.stdout and (root/'raw176/power/boot_id_before.txt').read_text().strip().encode() not in result.stdout
            detail = result.stdout.decode(errors='replace').strip() if ready else 'SSH_NOT_READY'
        except subprocess.TimeoutExpired:
            ready = False
            detail = 'SSH_PROBE_TIMEOUT'
        line = f'{datetime.now().astimezone().isoformat(timespec="seconds")} ATTEMPT={attempt} {detail}'
        assert password not in line
        print(line,flush=True)
        log.write(line+'\n');log.flush()
        if ready:
            result = subprocess.run([sys.executable,str(root/'probe_host.py'),'10.8.149.176',str(root/'after_power_A.sh')],timeout=100)
            raise SystemExit(result.returncode)
        time.sleep(5)
print('BOOT_WAIT_LIMIT_REACHED',flush=True)
raise SystemExit(2)
