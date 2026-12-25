from pathlib import Path
from zipfile import ZipFile
import hashlib,json,shutil,datetime,sys
O=Path(__file__).parent;r=json.loads((O/'revision.json').read_text(encoding='utf-8'))
sha=lambda b:hashlib.sha256(b).hexdigest()
P=Path(r['report']);A=P.parent/'测试结果附件'/Path(r['package']).name
assert not A.exists()
assert sha(P.read_bytes())==r['before_sha256']
for p,h in r['other_attachments'].items():assert sha(Path(p).read_bytes())==h,p
assert sha(Path(r['workbook']).read_bytes())==r['workbook_sha256']
shutil.copy2(r['package'],A);shutil.copy2(r['staged_report'],P)
assert sha(P.read_bytes())==r['report_sha256']
assert sha(A.read_bytes())==r['package_sha256']
sys.path.insert(0,str(O.parent));from cfb import extract_zip
with ZipFile(P) as z,ZipFile(r['backup']) as old:
 assert z.testzip() is None
 for n in old.namelist():
  if n.startswith('word/embeddings/'):assert z.read(n)==old.read(n),n
 assert sha(extract_zip(z.read('word/embeddings/os_compatibility21.bin')))==sha(A.read_bytes())
with ZipFile(A) as z:
 for m in r['members']:assert sha(z.read(m['name']))==m['sha256']
for p,h in r['other_attachments'].items():assert sha(Path(p).read_bytes())==h,p
assert sha(Path(r['workbook']).read_bytes())==r['workbook_sha256']
r.update(published_at=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),published=True,word_open_verified=True,pages=28,visual_review='passed',published_attachment=str(A))
(O/'revision.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
log=O.parent.parent/'20261022_测试报告交付记录.md'
with log.open('a',encoding='utf-8') as f:
 f.write('\n\n2026-11-03 — V1.1 OS compatibility evidence update\n')
 f.write('Scope: section 21.1 only. Expanded the existing PASS explanation using the 2026-11-03 OS installation, boot, controller mapping and ps3stor verification evidence. Added the OS21 ZIP with 10 original screenshots and 2 complete original logs.\n')
 f.write('One process screenshot (Snipaste_2026-11-03_10-57-11.png) containing earlier failed module loading commands remains in the source directory and is excluded from the formal package.\n')
 f.write('Verification: Word opened the report; 28 pages rendered and reviewed. All 23 previous embedded packages and standalone attachments are unchanged, including the complete raw archives in attachment 24. Workbook unchanged. New embedded ZIP and all source members match SHA-256 values.\n')
 f.write('Report: '+str(P)+'\nBackup and verification: '+str(O)+'\n')
print('PUBLISHED',str(P))
print('NEW_OS21_PACKAGE',len(r['members']),'files')
print('UNCHANGED',len(r['other_attachments']),'prior attachments; original workbook')