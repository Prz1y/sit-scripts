from pathlib import Path
import subprocess,tarfile,io
p=Path('outputs/20261021_host176_热备_Copyback_重建/remote.py')
ns={'__file__':str(p.resolve())};exec(p.read_text().split("if sys.argv[1] == 'fetch':")[0],ns)
r=subprocess.run(ns['ssh']+['tar -C /root/raid10i_spare_rebuild_20261021/disk_fw_same_20261022 -czf - .'],env=ns['env'],capture_output=True,timeout=60)
assert r.returncode==0
out=Path(__file__).parent/'raw';out.mkdir(exist_ok=True)
with tarfile.open(fileobj=io.BytesIO(r.stdout)) as t:
 for m in t.getmembers():
  p=Path(m.name);assert not p.is_absolute() and '..' not in p.parts
  if m.isfile():
   dest=out/p;dest.parent.mkdir(exist_ok=True,parents=True);dest.write_bytes(t.extractfile(m).read())
print('RAW_EVIDENCE_FETCHED')
