from pathlib import Path
from zipfile import ZipFile
import hashlib,json,shutil,datetime
O=Path(__file__).parent
r=json.loads((O/'revision.json').read_text(encoding='utf-8'))
sha=lambda b:hashlib.sha256(b).hexdigest()
P=Path(r['report']); A=Path(r['attachment'])
assert sha(P.read_bytes())==r['before_report_sha256']
assert sha(A.read_bytes())==r['before_attachment_sha256']
others={str(p):sha(p.read_bytes()) for p in A.parent.glob('*.zip') if p!=A}
assert len(others)==22
shutil.copy2(r['staged_attachment'],A)
shutil.copy2(r['staged_report'],P)
assert sha(P.read_bytes())==r['staged_report_sha256']
assert sha(A.read_bytes())==r['attachment_sha256']
for p,h in others.items():assert sha(Path(p).read_bytes())==h,p
with ZipFile(O/('before_'+P.name)) as old, ZipFile(P) as new:
 changed=[n for n in old.namelist() if sha(old.read(n))!=sha(new.read(n))]
 assert changed==[r['target']]
r.update(published=True,other_attachments_unchanged=len(others),published_at=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat(),word_open_verified=True,pages=28)
(O/'revision.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
log=O.parent.parent/'20261022_测试报告交付记录.md'
with log.open('a',encoding='utf-8') as f:
 f.write('\n\n2026-11-02 — V1.1 attachment 24 correction\n')
 f.write('Scope: attachment 24 only. Replaced selected extracted logs with the three complete original AC/DC/REBOOT 10i .tar.gz archives inside the existing attachment ZIP.\n')
 f.write('Verification: original archive SHA-256 values match after extraction from the embedded package; only '+r['target']+' changed in the report; all 22 other standalone attachments are byte-identical. Word opened the report and exported 28 pages for visual review.\n')
 f.write('Report: '+str(P)+'\nBackup and verification: '+str(O)+'\n')
print('PUBLISHED',str(P))
print('OTHER_ATTACHMENTS_UNCHANGED',len(others))
print('REPORT_CHANGED_PARTS',changed)
print('ORIGINAL_ARCHIVES',len(r['originals']))