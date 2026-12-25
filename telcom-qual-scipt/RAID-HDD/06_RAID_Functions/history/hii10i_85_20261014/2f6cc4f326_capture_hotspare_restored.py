import hashlib,io,json,os,re,shutil,subprocess,tarfile
from pathlib import Path
work=Path(__file__).parent
name='ps3cli_item09_spare_85_20261014_1053'
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"];env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
command='test -f /root/'+name+'/rebuild/result.txt && find /root/'+name+' -type f -exec sha256sum {} + > /root/item09_spare_final_snapshot.sha256 && tar -C /root -czf - '+name+' item09_spare_final_snapshot.sha256'
r=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85',command],capture_output=True,timeout=90,env=env)
assert r.returncode==0
(work/'hotspare_restored_raw.tgz').write_bytes(r.stdout)
extract=work/'captured_hotspare_restored';extract.mkdir(exist_ok=True)
with tarfile.open(fileobj=io.BytesIO(r.stdout),mode='r:gz') as tar:
 for member in tar.getmembers():
  target=(extract/member.name).resolve();assert target.is_relative_to(extract.resolve())
  assert not member.issym() and not member.islnk()
  if member.isdir():target.mkdir(parents=True,exist_ok=True)
  elif member.isfile():target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(tar.extractfile(member).read())
for line in (extract/'item09_spare_final_snapshot.sha256').read_text().splitlines():
 digest,path=line.split('  ',1);local=extract/path.removeprefix('/root/')
 assert hashlib.sha256(local.read_bytes()).hexdigest()==digest

print("HOTSPARE_RESTORATION_RAW_CAPTURED;REMOTE_LOCAL_SHA256=PASS")
