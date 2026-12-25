import hashlib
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
source = '/home/raid10i_supercap_20261020/cardA/in_1'
destination = '/home/raid10i_supercap_20261020/cardA/in_1'
log = root / 'transfer_input_85_to_176.txt'
with log.open('x', encoding='utf-8') as evidence, (root/'transfer_input_85_to_176.stderr.txt').open('xb') as errors:
    evidence.write('SOURCE_HOST=10.8.149.85\nDESTINATION_HOST=10.8.149.176\nTRANSFER=SSH binary stream\n')
    evidence.write('SOURCE_COMMAND=cat ' + source + '\n')
    evidence.write('DESTINATION_COMMAND=set -o noclobber; cat > ' + destination + '\n')
    evidence.flush()
    reader = subprocess.Popen(prefix + ['root@10.8.149.85', 'cat ' + source], stdout=subprocess.PIPE, stderr=errors, env=env)
    writer = subprocess.Popen(prefix + ['root@10.8.149.176', 'set -o noclobber; cat > ' + destination], stdin=subprocess.PIPE, stdout=errors, stderr=errors, env=env)
    digest = hashlib.md5()
    total = 0
    try:
        while True:
            chunk = reader.stdout.read(4*1024*1024)
            if not chunk:
                break
            writer.stdin.write(chunk)
            digest.update(chunk)
            total += len(chunk)
            if total % (1024**3) == 0:
                print('TRANSFERRED_BYTES=' + str(total), flush=True)
        writer.stdin.close()
        rc_source = reader.wait(timeout=30)
        rc_destination = writer.wait(timeout=30)
    except BaseException:
        reader.terminate()
        writer.terminate()
        raise
    evidence.write(f'BYTES={total}\nMD5={digest.hexdigest()}\nSOURCE_EXIT={rc_source}\nDESTINATION_EXIT={rc_destination}\n')
    assert total == 17179869184 and digest.hexdigest() == 'be36fd720c8b1b956083ce64cb629e4d'
    assert rc_source == rc_destination == 0
print('TRANSFER_COMPLETE; remote file MD5 verification required', flush=True)
