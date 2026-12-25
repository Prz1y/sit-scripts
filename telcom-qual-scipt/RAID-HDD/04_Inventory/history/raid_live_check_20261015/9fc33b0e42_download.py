from pathlib import Path
import subprocess
import hashlib
import tarfile
import json

base = Path(__file__).parent
exec((base/'query.py').read_text(encoding='utf-8').split('payload =')[0])
command = ['wsl', '--exec', 'timeout', '90', '/usr/bin/sshpass', '-e', '/usr/bin/ssh', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=8', 'root@10.8.149.176']
archive = base/'176_hdd_vd_perf_20261014_165019.tar.gz'
with archive.open('wb') as output:
    r = subprocess.run(command+['tar -czf - -C /root hdd_vd_perf'],stdout=output,stderr=subprocess.PIPE,env=environment,timeout=100)
if r.returncode:
    raise SystemExit('SSH download failed, code='+str(r.returncode))
r=subprocess.run(command+['cd /root && find hdd_vd_perf -type f -exec sha256sum {} +'],capture_output=True,env=environment,timeout=100)
if r.returncode:
    raise SystemExit('Remote hash query failed')
manifest=r.stdout.decode('utf-8')
(base/'176_remote_SHA256SUMS.txt').write_text(manifest,encoding='utf-8')
hashes={line[66:]:line[:64] for line in manifest.splitlines()}
destination=base/'source_176'
destination.mkdir(exist_ok=True)
verified=0
with tarfile.open(archive,'r:gz') as t:
    for member in t.getmembers():
        if not member.isfile():
            continue
        target=(destination/member.name).resolve()
        if not target.is_relative_to(destination.resolve()):
            raise SystemExit('Unsafe archive path')
        content=t.extractfile(member).read()
        if hashlib.sha256(content).hexdigest()!=hashes.get(member.name):
            raise SystemExit('Hash mismatch: '+member.name)
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(content)
        verified+=1
print(json.dumps({'archive':str(archive),'bytes':archive.stat().st_size,'verified_files':verified,'remote_files':len(hashes)},ensure_ascii=False))
