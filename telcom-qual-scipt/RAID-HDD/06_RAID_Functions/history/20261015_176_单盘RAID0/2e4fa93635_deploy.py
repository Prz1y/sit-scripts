import os
import re
import shutil
import subprocess
from pathlib import Path

root = Path(__file__).parent
source = Path(r'D:\working2\9月\zcode work space\hdd_fio_test.sh')
payload = source.read_bytes().replace(b'\r', b'')
(root/'hdd_fio_test.sh').write_bytes(payload)
compile(payload.decode().split("<<'PYCOLLECT'", 1)[1].split('\nPYCOLLECT', 1)[0], 'collect.py', 'exec')
config = Path(r'D:\randomaistuff\.codex\AGENTS.md.bak.20261014-144041').read_text(encoding='utf-8')
password = re.search(r"SSHPASS='([^']+)'", config).group(1)
env = os.environ.copy()
env['SSHPASS'] = password
env['WSLENV'] = env.get('WSLENV', '') + ':SSHPASS/u'
ssh = ['wsl','--exec','/usr/bin/sshpass','-e','/usr/bin/ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=yes','-o','ServerAliveInterval=10','-o','ServerAliveCountMax=2','root@10.8.149.176']
def call(command, data=None, timeout=50):
    result = subprocess.run(ssh+[command], input=data, capture_output=True, env=env, timeout=timeout)
    if result.returncode:
        raise RuntimeError((result.stdout+result.stderr).decode(errors='replace').replace(password,'[redacted]'))
    return result.stdout
remote = '/root/hdd_12raid0_20261015'
for path in list(root.glob('*.sh')) + list(root.glob('*.conf')):
    result = subprocess.run(['wsl','--exec','bash','-n'],input=path.read_bytes().replace(b'\r',b''),capture_output=True,timeout=20)
    assert result.returncode == 0, (path.name,result.stderr)
call('mkdir '+remote+' && mkdir '+remote+'/baseline')
for name in ('hdd_fio_test.sh','hdd_12raid0.conf','smoke.conf','gate.py','worker.sh','launch.sh'):
    data = (root/name).read_bytes().replace(b'\r',b'')
    call('cat > '+remote+'/'+name, data)
    if name.endswith(('.sh','.conf')):
        call('bash -n '+remote+'/'+name)
output = call('bash '+remote+'/launch.sh')
(root/'部署输出.txt').write_bytes(output)
print(output.decode(errors='replace'))
