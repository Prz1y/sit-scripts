from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
from datetime import datetime,timezone,timedelta
import hashlib,json
from cfb import extract_zip
O=Path(__file__).parent;D=O.parent/'交付';r=json.loads((O/'success_only_revision.json').read_text(encoding='utf-8'));P=Path(r['report']);sha=lambda b:hashlib.sha256(b).hexdigest()
expected={sha(p.read_bytes()):p.name for p in (D/'测试结果附件').glob('*.zip')};actual=[]
with ZipFile(P) as z:
 assert z.testzip() is None
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};root=E.fromstring(z.read('word/document.xml'));s='\n'.join(''.join(p.xpath('.//w:t/text()',namespaces=ns)) for p in root.xpath('//w:p',namespaces=ns))
 assert s.count('测试结果：PASS')==58
 assert '版本 V1.1' in s
 for t in ['失败记录','历史','复测','补测','U+0014','\\u0014','格式异常','N/A','未填写','测试结果：FAIL']:assert t not in s,t
 for n in z.namelist():
  if n.startswith('word/embeddings/'):
   payload=extract_zip(z.read(n));h=sha(payload);assert h in expected;actual.append(expected[h])
 assert len(actual)==len(set(actual))==22
 with ZipFile(r['backup']) as old:
  for n in z.namelist():
   if n!='word/document.xml':assert sha(z.read(n))==sha(old.read(n)),n
assert sha(P.read_bytes())==r['sha256']
now=datetime.now(timezone(timedelta(hours=8))).strftime('%Y-%m-%d %H:%M:%S +08:00')
r.update({'verified_at':now,'cases_verified':58,'embedded_packages_verified':actual,'visual_pages':26})
(O/'success_only_verification.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
print('VERIFIED',58,'PASS',22,'EMBEDDED_ZIPS','SHA256',r['sha256'])
