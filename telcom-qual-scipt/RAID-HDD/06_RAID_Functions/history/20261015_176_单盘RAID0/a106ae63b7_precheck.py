import os
import re
import subprocess
import sys
from pathlib import Path

root = Path(__file__).parent
config = Path(r'D:\randomaistuff\.codex\AGENTS.md.bak.20261014-144041').read_text(encoding='utf-8')
match = re.search(r"SSHPASS='([^']+)'", config)
if not match:
    raise SystemExit('Credential reference unavailable')
password = match.group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
source = sys.argv[1] if len(sys.argv) > 1 else 'precheck.sh'
payload = (root / source).read_bytes().replace(b'\r', b'')
ssh = ['wsl', '--exec', '/usr/bin/sshpass', '-e', '/usr/bin/ssh', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=yes', '-o', 'ServerAliveInterval=10', '-o', 'ServerAliveCountMax=2', 'root@10.8.149.176']
for command in (['wsl', '--exec', 'bash', '-n'], ssh + ['bash -n']):
    result = subprocess.run(command, input=payload, capture_output=True, env=env, timeout=35)
    if result.returncode:
        print(result.stderr.decode(errors='replace').replace(password, '[redacted]'))
        raise SystemExit(result.returncode)
remote = '/root/raid0_12vd_20261015'
if source == 'execute.sh':
    for command, data in [('mkdir -p ' + remote, None), ('cat > ' + remote + '/execute.sh', payload), ('bash -n ' + remote + '/execute.sh', None)]:
        check = subprocess.run(ssh + [command], input=data, capture_output=True, env=env, timeout=35)
        if check.returncode:
            raise SystemExit(check.stderr.decode(errors='replace').replace(password, '[redacted]'))
    command = 'bash ' + remote + '/execute.sh'
else:
    command = 'bash -s'
result = subprocess.run(ssh + [command], input=payload if source != 'execute.sh' else None, capture_output=True, env=env, timeout=60)
output = (result.stdout + result.stderr).decode(errors='replace').replace(password, '[redacted]')
(root / (source + '.output.txt')).write_text(output, encoding='utf-8')
if source != 'precheck.sh':
    print(output)
    print('SSH_EXIT_CODE=' + str(result.returncode))
    raise SystemExit(result.returncode)
for line in output.splitlines():
    if any(token in line for token in ('SYSTEM_SERIAL', 'Status ', 'Description ', 'Progress', 'Active Operations', 'Count', 'SSH_EXIT', 'Time ', 'Failure')):
        print(line)
print('SSH_EXIT_CODE=' + str(result.returncode))
