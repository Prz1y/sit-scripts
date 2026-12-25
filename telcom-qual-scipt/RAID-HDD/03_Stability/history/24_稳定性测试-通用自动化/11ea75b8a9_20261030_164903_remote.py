import os
import re
import subprocess
import sys
import io
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TARGET = '10.8.149.176'
assert TARGET == '10.8.149.176'
secret_source = Path(r'D:\randomaistuff\_backup_AGENTS_global_original_zh.md')
match = re.search(r"SSHPASS='([^']+)'", secret_source.read_text(encoding='utf-8'))
if not match:
    raise SystemExit('Credential source unavailable')
password = match.group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
ssh = ['wsl', '--exec', '/usr/bin/sshpass', '-e', '/usr/bin/ssh',
       '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=yes',
       '-o', 'ServerAliveInterval=10', '-o', 'ServerAliveCountMax=2', 'root@' + TARGET]
if sys.argv[1] == 'fetch':
    remote_dir = sys.argv[2] if len(sys.argv) > 2 else '/root/hdd_jbod_20261022'
    local_name = sys.argv[3] if len(sys.argv) > 3 else 'raw176_jbod'
    result = subprocess.run(ssh + ['tar -C ' + remote_dir + ' -cf - .'],
                            capture_output=True, env=env, timeout=300)
    if result.returncode:
        raise SystemExit('Fetch failed: ' + str(result.returncode))
    destination = ROOT / local_name
    count = 0
    with tarfile.open(fileobj=io.BytesIO(result.stdout), mode='r:') as archive:
        for member in archive.getmembers():
            relative = Path(member.name)
            assert not relative.is_absolute() and '..' not in relative.parts
            if member.isfile():
                target = destination / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(archive.extractfile(member).read())
                count += 1
    print('FILES_FETCHED=' + str(count))
    sys.exit(0)
source = ROOT / sys.argv[1]
payload = source.read_bytes().replace(b'\r', b'')
local = subprocess.run(['wsl', '--exec', 'bash', '-n'], input=payload, capture_output=True, timeout=30)
if local.returncode:
    raise SystemExit(local.stderr.decode(errors='replace'))
remote_path = '/root/ctyun_reboot_10i_20261030_164903/' + source.name
upload = 'umask 077; mkdir -p /root/ctyun_reboot_10i_20261030_164903; cat > ' + remote_path
for command, data in [(upload, payload), ('bash -n ' + remote_path, None)]:
    result = subprocess.run(ssh + [command], input=data, capture_output=True, env=env, timeout=40)
    if result.returncode:
        raise SystemExit(result.stderr.decode(errors='replace').replace(password, '[redacted]'))
if len(sys.argv) > 2 and sys.argv[2] == '--stage-only':
    print('UPLOADED_AND_SYNTAX_CHECKED=' + remote_path)
    sys.exit(0)
result = subprocess.run(ssh + ['bash ' + remote_path], capture_output=True, env=env,
                        timeout=int(sys.argv[3]) if len(sys.argv) > 3 else 100)
output = result.stdout
assert password.encode() not in output, 'Secret unexpectedly present in output'
destination = ROOT / (sys.argv[2] if len(sys.argv) > 2 else source.name + '.txt')
destination.write_bytes(output)
(ROOT / (destination.name + '.transport.txt')).write_bytes(result.stderr)
if len(output) < 14000:
    print(output.decode(errors='replace').replace(TARGET, '[host176]'))
else:
    print('OUTPUT_SAVED=' + str(destination) + ';BYTES=' + str(len(output)))
print('SSH_EXIT_CODE=' + str(result.returncode))
sys.exit(result.returncode)
