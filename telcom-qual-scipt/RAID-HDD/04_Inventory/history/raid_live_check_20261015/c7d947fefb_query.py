import ast
import concurrent.futures
import os
from pathlib import Path
import re
import subprocess
import sys

base = Path(__file__).parent
old = Path('D:/working2/9月/zcode work space/common_ps3cli_20261013/remote_common.py')
tree = ast.parse(old.read_text(encoding='utf-8'))
assignment = next(n for n in tree.body if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'password' for t in n.targets))
ns = {'re': re, 'config': Path('D:/randomaistuff/.codex/AGENTS.md.bak.20261014-144041').read_text(encoding='utf-8')}
exec(compile(ast.Module(body=[assignment], type_ignores=[]), 'saved_auth', 'exec'), ns)
environment = os.environ.copy()
environment['SSHPASS'] = ns['password']
environment['WSLENV'] = environment.get('WSLENV', '') + ':SSHPASS'
payload = (base / sys.argv[1]).read_bytes().replace(b'\r', b'')
check = subprocess.run(['wsl', '--exec', 'bash', '-n'], input=payload, capture_output=True, timeout=20)
if check.returncode:
    raise SystemExit('Local Bash syntax check failed')

def query(host):
    command = ['wsl', '--exec', 'timeout', '55', '/usr/bin/sshpass', '-e', '/usr/bin/ssh', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=8', '-o', 'ServerAliveInterval=5', '-o', 'ServerAliveCountMax=2', 'root@' + host]
    result = subprocess.run(command + ['bash -n'], input=payload, capture_output=True, env=environment, timeout=25)
    if result.returncode == 0:
        result = subprocess.run(command + ['bash -s'], input=payload, capture_output=True, env=environment, timeout=60)
    output = (result.stdout + result.stderr).decode('utf-8', errors='replace').replace(ns['password'], '[REDACTED]')
    (base / (host.rsplit('.', 1)[1] + '_' + sys.argv[1] + '.txt')).write_text(output, encoding='utf-8')
    return host, result.returncode, output

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    for host, code, output in pool.map(query, sys.argv[2:] or ['10.8.149.85', '10.8.149.176']):
        print('HOST=' + host + ' SSH_EXIT_CODE=' + str(code))
        print(output)
