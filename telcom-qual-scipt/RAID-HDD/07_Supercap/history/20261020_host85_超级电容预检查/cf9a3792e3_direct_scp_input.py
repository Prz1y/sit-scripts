import os
import re
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parent
password = re.search(r"SSHPASS='([^']+)'", Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md').read_text(encoding='utf-8')).group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
prefix = ['wsl', '--exec', '/usr/bin/sshpass', '-e', '/usr/bin/ssh', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=yes', '-o', 'ServerAliveInterval=10', '-o', 'ServerAliveCountMax=2']
def call(host, command, data=None, timeout=40):
    r = subprocess.run(prefix + ['root@' + host, command], input=data, capture_output=True, env=env, timeout=timeout)
    assert password.encode() not in r.stdout + r.stderr
    if r.returncode:
        raise RuntimeError(str(r.returncode) + ': ' + r.stderr.decode(errors='replace'))
    return r.stdout

# Stop only the original, precisely matched relay source process.
print(call('10.8.149.85', "for p in $(pgrep -f '^cat /home/raid10i_supercap_20261020/cardA/in_1$'); do kill -TERM \"$p\"; done; echo RELAY_SOURCE_STOPPED").decode(), flush=True)
known = subprocess.run(['wsl', '--exec', 'ssh-keygen', '-F', '10.8.149.85'], capture_output=True, timeout=20)
assert known.returncode == 0
base = '/root/raid10i_supercap_20261020'
call('10.8.149.176', 'umask 077; cat > ' + base + '/known_hosts_source', known.stdout)
askpass = b'#!/bin/bash\nprintf "%s\\n" "$SSHPASS"\n'
call('10.8.149.176', 'umask 077; cat > ' + base + '/askpass_env.sh; chmod 700 ' + base + '/askpass_env.sh', askpass)
script = '''set -Eeuo pipefail
base=/root/raid10i_supercap_20261020
target=/home/raid10i_supercap_20261020/cardA/in_1
if [[ -e "$target" ]]; then mv -n "$target" "$target.partial_relay_$(date +%Y%m%d_%H%M%S)"; fi
date -Is
export SSHPASS SSH_ASKPASS="$base/askpass_env.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=unused:0
echo 'COMMAND: scp -o StrictHostKeyChecking=yes -o UserKnownHostsFile=known_hosts_source root@10.8.149.85:/home/raid10i_supercap_20261020/cardA/in_1 /home/raid10i_supercap_20261020/cardA/in_1'
scp -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$base/known_hosts_source" root@10.8.149.85:/home/raid10i_supercap_20261020/cardA/in_1 "$target"
echo SCP_EXIT_CODE=0
stat -c '%n %s bytes' "$target"
md5sum "$target"
date -Is
'''
call('10.8.149.176', 'cat > ' + base + '/direct_scp.sh', script.encode())
call('10.8.149.176', 'bash -n ' + base + '/direct_scp.sh')
command = 'read -r SSHPASS; export SSHPASS; bash ' + base + '/direct_scp.sh > ' + base + '/direct_scp.txt 2>&1'
print('DIRECT_SCP_STARTED', flush=True)
r = subprocess.run(prefix + ['root@10.8.149.176', command], input=(password+'\n').encode(), capture_output=True, env=env, timeout=600)
assert password.encode() not in r.stdout + r.stderr
data = call('10.8.149.176', 'cat ' + base + '/direct_scp.txt')
(root/'direct_scp_input.txt').write_bytes(data)
(root/'direct_scp_input.stderr.txt').write_bytes(r.stderr)
print(data.decode(errors='replace'), flush=True)
print('SSH_EXIT_CODE=' + str(r.returncode), flush=True)
assert r.returncode == 0
assert b'be36fd720c8b1b956083ce64cb629e4d' in data
