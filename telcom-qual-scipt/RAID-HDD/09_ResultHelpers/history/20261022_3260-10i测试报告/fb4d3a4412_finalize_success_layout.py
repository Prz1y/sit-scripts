from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
from lxml import etree as E
import json,hashlib,shutil
O=Path(__file__).parent;r=json.loads((O/'success_only_revision.json').read_text(encoding='utf-8'));P=Path(r['report']);ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'};W='{'+ns['w']+'}'
with ZipFile(P) as z:parts={n:z.read(n) for n in z.namelist()}
root=E.fromstring(parts['word/document.xml'])
for p in root.xpath('//w:body/w:p',namespaces=ns):
 if ''.join(p.xpath('.//w:t/text()',namespaces=ns))=='27.10 Health':
  E.SubElement(p.find(W+'pPr'),W+'pageBreakBefore')
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8',standalone=True)
staged=O/'success_only_layout.docx'
with ZipFile(staged,'w',ZIP_DEFLATED,compresslevel=6) as z:
 for n,b in parts.items():z.writestr(n,b)
with ZipFile(staged) as z:assert z.testzip() is None
assert hashlib.sha256(P.read_bytes()).hexdigest()==r['sha256']
shutil.copy2(staged,P);r['sha256']=hashlib.sha256(P.read_bytes()).hexdigest();r['layout']='27.10 Health starts a new page to keep its evidence together'
(O/'success_only_revision.json').write_text(json.dumps(r,ensure_ascii=False,indent=2),encoding='utf-8')
print(r['sha256'])
