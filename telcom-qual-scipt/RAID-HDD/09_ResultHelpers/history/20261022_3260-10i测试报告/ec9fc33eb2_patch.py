from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import hashlib,json,sys
O=Path(__file__).parent
rec=json.loads((O/'revision.json').read_text(encoding='utf-8'))
sys.path.insert(0,str(O.parent))
from cfb import extract_zip
sha=lambda b:hashlib.sha256(b).hexdigest()
with ZipFile(O/'attachment.docx') as z:
 ns=[n for n in z.namelist() if n.startswith('word/embeddings/')]
 assert len(ns)==1
 payload=z.read(ns[0])
assert sha(extract_zip(payload))==rec['attachment_sha256']
P=Path(rec['report']); assert sha(P.read_bytes())==rec['before_report_sha256']
out=O/P.name
with ZipFile(P) as src,ZipFile(out,'w',ZIP_DEFLATED) as dst:
 for info in src.infolist():dst.writestr(info,payload if info.filename==rec['target'] else src.read(info.filename))
with ZipFile(P) as src,ZipFile(out) as dst:
 assert dst.testzip() is None
 assert src.namelist()==dst.namelist()
 changed=[n for n in src.namelist() if sha(src.read(n))!=sha(dst.read(n))]
 assert changed==[rec['target']],changed
 embedded=extract_zip(dst.read(rec['target']))
 assert sha(embedded)==rec['attachment_sha256']
 import io
 with ZipFile(io.BytesIO(embedded)) as z:
  assert sorted(z.namelist())==sorted(r['name'] for r in rec['originals'])
  for r in rec['originals']:assert sha(z.read(r['name']))==r['sha256']
rec.update(staged_report=str(out),staged_report_sha256=sha(out.read_bytes()),changed_parts=changed,other_parts_unchanged=True)
(O/'revision.json').write_text(json.dumps(rec,ensure_ascii=False,indent=2),encoding='utf-8')
print('STAGED_OK only changed:',changed)