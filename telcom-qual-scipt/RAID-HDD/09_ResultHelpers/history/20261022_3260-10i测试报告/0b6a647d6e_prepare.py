from pathlib import Path
from zipfile import ZipFile, ZIP_STORED
import hashlib, json, shutil, sys, tarfile
B=Path(r'D:\working2\9月\zcode work space\20261022_3260-10i测试报告')
O=Path(__file__).parent
D=B/'交付'
P=D/'MH221-5T_灵达3260-10i新固件测试报告_V1.1.docx'
A=D/'测试结果附件/24_稳定性测试_成功证据.zip'
S=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\24、稳定性测试-通用自动化\10i')
sha=lambda b:hashlib.sha256(b).hexdigest()
sys.path.insert(0,str(B/'_work'))
from cfb import extract_zip
assert not (O/'revision.json').exists()
originals=sorted(S.glob('*.tar.gz'))
assert len(originals)==3
assert {p.name.split('-')[0] for p in originals}=={'AC','DC','REBOOT'}
# Preserve the exact report and the replaced attachment outside the delivery folder.
for p in (P,A):
 out=O/('before_'+p.name)
 assert not out.exists()
 shutil.copy2(p,out)
 assert sha(out.read_bytes())==sha(p.read_bytes())
old_hash=sha(A.read_bytes())
with ZipFile(P) as z:
 targets=[n for n in z.namelist() if n.startswith('word/embeddings/') and sha(extract_zip(z.read(n)))==old_hash]
assert len(targets)==1,targets
out=O/A.name
records=[]
with ZipFile(out,'w',ZIP_STORED) as z:
 for p in originals:
  # Read the full gzip stream and every tar entry without extracting paths.
  with tarfile.open(p,'r:gz') as t:
   entries=0
   for m in t:
    if m.isfile():
     f=t.extractfile(m)
     while f.read(1024*1024):pass
     entries+=1
  z.write(p,p.name)
  records.append({'name':p.name,'source':str(p),'bytes':p.stat().st_size,'sha256':sha(p.read_bytes()),'tar_files':entries})
with ZipFile(out) as z:
 assert z.testzip() is None
 for rec in records:assert sha(z.read(rec['name']))==rec['sha256']
rec={'report':str(P),'attachment':str(A),'target':targets[0],'before_report_sha256':sha(P.read_bytes()),'before_attachment_sha256':old_hash,'staged_attachment':str(out),'attachment_sha256':sha(out.read_bytes()),'originals':records}
(O/'revision.json').write_text(json.dumps(rec,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(rec,ensure_ascii=False,indent=2))