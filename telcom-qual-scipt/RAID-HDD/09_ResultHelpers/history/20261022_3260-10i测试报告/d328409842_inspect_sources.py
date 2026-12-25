from pathlib import Path
from zipfile import ZipFile
from lxml import etree as E
import json, hashlib, collections
import openpyxl

OUT=Path(__file__).parent
ROOT=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
REF=Path(r'D:\xwechat_files\wxid_s5siag7v8iat22_2a8f\msg\file\2026-07\天翼云紫金NVME测试报告_亿联6.4T.docx')
NS={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
with ZipFile(REF) as z:
    doc=E.fromstring(z.read('word/document.xml'))
    lines=[]
    for i,el in enumerate(doc.find('w:body',NS)):
        if E.QName(el).localname=='tbl':
            lines.append(f'TABLE {i}')
            for row in el.findall('w:tr',NS):
                lines.append(' | '.join(''.join(c.itertext()) if False else '\n'.join(''.join(p.xpath('.//w:t/text()',namespaces=NS)) for p in c.findall('w:p',NS)) for c in row.findall('w:tc',NS)))
        else:
            t=''.join(el.xpath('.//w:t/text()',namespaces=NS))
            if t: lines.append(f'P {i}: {t}')
    (OUT/'reference.txt').write_text('\n'.join(lines),encoding='utf-8')
    inventory=[{'name':x.filename,'size':x.file_size,'sha256':hashlib.sha256(z.read(x.filename)).hexdigest()} for x in z.infolist()]
    (OUT/'reference_parts.json').write_text(json.dumps(inventory,ensure_ascii=False,indent=2),encoding='utf-8')
    print('REFERENCE', len(inventory), 'parts', len(doc.xpath('.//w:object',namespaces=NS)), 'objects')
wb=openpyxl.load_workbook(ROOT/'SAS卡RAID卡测试用例V1.0_20260624.xlsx',data_only=True)
data={}
for s in wb:
    data[s.title]=[{'row':r,'values':[s.cell(r,c).value for c in range(1,s.max_column+1)]} for r in range(1,s.max_row+1) if any(s.cell(r,c).value is not None for c in range(1,s.max_column+1))]
(OUT/'workbook.json').write_text(json.dumps(data,ensure_ascii=False,indent=2,default=str),encoding='utf-8')
files=[]
for p in ROOT.rglob('*'):
    if p.is_file(): files.append({'path':str(p.relative_to(ROOT)),'size':p.stat().st_size,'mtime':p.stat().st_mtime})
(OUT/'files.json').write_text(json.dumps(files,ensure_ascii=False,indent=2),encoding='utf-8')
print('FILES',len(files),'EXT',collections.Counter(Path(x['path']).suffix.lower() for x in files))
print('SHEETS',[(s.title,s.max_row,s.max_column) for s in wb])
