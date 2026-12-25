import hashlib,io,json,os,subprocess,tarfile
from pathlib import Path
root=Path(__file__).parent
names=['ps3cli_item09_os_85_20261014','ps3cli_item09_os_85_20261014_round2']
env=os.environ.copy();env['SSHPASS']=os.environ["SSHPASS"];env['WSLENV']=env.get('WSLENV','')+(':SSHPASS' if env.get('WSLENV') else 'SSHPASS')
command="timeout 45 bash -c 'until test -f /root/"+names[1]+"/script_exit.txt; do sleep 3; done' && tar -C /root -czf - "+' '.join(names)
r=subprocess.run(['wsl','/usr/bin/sshpass','-e','ssh','-o','ConnectTimeout=10','-o','StrictHostKeyChecking=accept-new','root@10.8.149.85',command],capture_output=True,timeout=90,env=env)
if r.returncode!=0:print('NOT_READY_OR_TRANSFER_FAILED='+str(r.returncode));raise SystemExit(2)
archive=root/'short_run_raw.tgz';archive.write_bytes(r.stdout)
extract=root/'captured_short_run';extract.mkdir(exist_ok=True)
with tarfile.open(fileobj=io.BytesIO(r.stdout),mode='r:gz') as tar:
 for member in tar.getmembers():
  target=(extract/member.name).resolve()
  assert target.is_relative_to(extract.resolve())
  assert not member.issym() and not member.islnk()
  if member.isdir():target.mkdir(parents=True,exist_ok=True)
  elif member.isfile():target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(tar.extractfile(member).read())
manifest={str(p.relative_to(extract)):hashlib.sha256(p.read_bytes()).hexdigest() for p in extract.rglob('*') if p.is_file()}
(root/'capture_sha256.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
run=extract/names[1]
print('RAW_CAPTURE_FILES='+str(len(manifest))+'; SCRIPT_EXIT='+ (run/'script_exit.txt').read_text().strip())
for p in sorted((run/'cases').glob('*/result.txt')):print(p.parent.name+':'+p.read_text().strip())
print('FIXTURE_VD='+ (run/'rebuild_vd_id.txt').read_text().strip() if (run/'rebuild_vd_id.txt').exists() else 'FIXTURE_NOT_READY')