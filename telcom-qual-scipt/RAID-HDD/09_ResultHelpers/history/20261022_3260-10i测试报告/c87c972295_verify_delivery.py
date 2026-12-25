from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
import json,hashlib,re,collections,io
from cfb import extract_zip
O=Path(__file__).parent;D=O.parent/'交付';R=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i');REF=Path(r'D:\xwechat_files\wxid_s5siag7v8iat22_2a8f\msg\file\2026-07\天翼云紫金NVME测试报告_亿联6.4T.docx')
sha=lambda x:hashlib.sha256(x).hexdigest()
report=next(D.glob('*.docx'));packages={p.name:p for p in (D/'测试结果附件').glob('*.zip')};expected={sha(p.read_bytes()):p.name for p in packages.values()};verified=[]
with ZipFile(report) as z:
 assert z.testzip() is None
 root=E.fromstring(z.read('word/document.xml'));ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};text='\n'.join(root.xpath('//w:t/text()',namespaces=ns))
 assert len(root.xpath('//w:object',namespaces=ns))==len(packages)
 for n in z.namelist():
  if n.startswith('word/embeddings/'):
   b=extract_zip(z.read(n));h=sha(b);assert h in expected,(n,h);verified.append(expected[h])
 assert len(verified)==len(set(verified))==len(packages)
 # All structures unrelated to new report content remain byte-for-byte preserved.
 for x in json.loads((O/'reference_parts.json').read_text(encoding='utf-8')):
  n=x['name']
  if n.startswith(('word/embeddings/','word/media/')) or n in ['word/document.xml','word/_rels/document.xml.rels','[Content_Types].xml','docProps/core.xml']:continue
  assert sha(z.read(n))==x['sha256'],n
 assert 'CTCU43A216T400' not in text and 'NVMe：' not in text
 assert text.count('测试结果：')==71,text.count('测试结果：')
 # Document must retain original page geometry.
 with ZipFile(REF) as rz:
  old=E.fromstring(rz.read('word/document.xml')).find('.//w:sectPr',ns)
  assert E.tostring(old)==E.tostring(root.find('.//w:sectPr',ns))
  for x in json.loads((O/'reference_parts.json').read_text(encoding='utf-8')):assert sha(rz.read(x['name']))==x['sha256']
for name,p in packages.items():
 with ZipFile(p) as z:
  assert z.testzip() is None
  for n in z.namelist():
   assert not re.search(r'result|readme|criteria|判定|验收|审计|汇总|\.md$|\.py$|\.sh$|node_modules|\.zip$|\.tar\.gz$',n,re.I),(name,n)
ledger=json.loads((O/'evidence_ledger.json').read_text(encoding='utf-8'));checks=0
archives={name:ZipFile(p) for name,p in packages.items()}
for x in ledger:
 assert sha(archives[x['package']].read(x['member']))==x['sha256']
 if '::' not in x['source']:assert sha(Path(x['source']).read_bytes())==x['sha256']
 checks+=1
for z in archives.values():z.close()
import openpyxl
wb=openpyxl.load_workbook(R/'SAS卡RAID卡测试用例V1.0_20260624.xlsx',data_only=True);s=wb.active;baseline=next(iter(json.loads((O/'workbook.json').read_text(encoding='utf-8')).values()))
for x in baseline:
 assert [s.cell(x['row'],c).value for c in range(1,9)]==x['values'],('source workbook changed',x['row'])
counts=collections.Counter(x['values'][6] for x in baseline[1:]);print('COUNTS',counts)
result={'report':str(report),'report_sha256':sha(report.read_bytes()),'packages':len(packages),'embedded_roundtrip':verified,'source_and_archive_members_verified':checks,'cases':71,'counts':dict((str(k),v) for k,v in counts.items()),'source_doc_unchanged':True,'source_xlsx_values_unchanged':True}
(O/'verification.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8');print(json.dumps(result,ensure_ascii=False))
