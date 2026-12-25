from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import xml.etree.ElementTree as ET
import re
import hashlib
import json
import os
import shutil
import openpyxl

base=Path(__file__).parent
plans=json.loads((base/'classification_plan.json').read_text(encoding='utf-8'))
project=Path('D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i')
target=project/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
original=base/'归档前备份'/target.name
assert hashlib.sha256(target.read_bytes()).digest()==hashlib.sha256(original.read_bytes()).digest(),'Workbook changed during task'
ns={'m':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
cells={f'{c}{p["row"]}' for p in plans for c in 'FGH'}
stage=base/'case_values_staged.xlsx'
with ZipFile(stage) as z:
    strings=[]
    if 'xl/sharedStrings.xml' in z.namelist():
        strings=[''.join(n.itertext()) for n in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si',ns)]
    root=ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
    authored={}
    for c in root.findall('.//m:c',ns):
        addr=c.attrib['r']
        if addr not in cells:continue
        v=c.find('m:v',ns)
        if c.attrib.get('t')=='s': value=strings[int(v.text)]
        elif c.attrib.get('t')=='inlineStr': value=''.join(c.find('m:is',ns).itertext())
        else:value=v.text
        authored[addr]=value
assert set(authored)==cells
from xml.sax.saxutils import escape
with ZipFile(original) as zin:
    oldxml=zin.read('xl/worksheets/sheet1.xml').decode('utf-8')
    newxml=oldxml
    for addr,value in authored.items():
        pattern=r'<c\b(?=[^>]*\br="'+addr+r'")(?:[^>]*/>|[^>]*>.*?</c>)'
        matches=list(re.finditer(pattern,newxml,re.S))
        assert len(matches)==1,(addr,len(matches))
        old=matches[0].group()
        attributes=re.match(r'<c\b([^>]*?)(?:/?>)',old).group(1).rstrip('/')
        attributes=re.sub(r'\s+t="[^"]*"','',attributes)
        replacement='<c'+attributes+' t="inlineStr"><is><t>'+escape(value)+'</t></is></c>'
        newxml=newxml[:matches[0].start()]+replacement+newxml[matches[0].end():]
    def without_targets(xml):
        for addr in cells:
            xml=re.sub(r'<c\b(?=[^>]*\br="'+addr+r'")(?:[^>]*/>|[^>]*>.*?</c>)','',xml,flags=re.S)
        return xml
    assert without_targets(oldxml)==without_targets(newxml)
    patched=base/'case_final_verified.xlsx'
    with ZipFile(patched,'w',ZIP_DEFLATED) as zout:
        for info in zin.infolist():
            zout.writestr(info,newxml.encode('utf-8') if info.filename=='xl/worksheets/sheet1.xml' else zin.read(info.filename))
with ZipFile(original) as a,ZipFile(patched) as b:
    changed=[n for n in a.namelist() if a.read(n)!=b.read(n)]
    assert changed==['xl/worksheets/sheet1.xml']
a=openpyxl.load_workbook(original); b=openpyxl.load_workbook(patched)
changes=[]
for s in a:
    for row in s:
        for c in row:
            d=b[s.title][c.coordinate]
            assert c._style==d._style
            if c.value!=d.value:changes.append(c.coordinate)
assert set(changes)==cells
assert a.active['G52'].value==b.active['G52'].value
os.replace(patched,target)
support=base/'报告生成辅助文件';support.mkdir(exist_ok=True)
archives=[]
for plan in plans:
    folder=Path(plan['folder'])
    for p in folder.glob('*.inspect.ndjson'):
        shutil.move(p,support/(plan['mode']+'_'+p.name))
    report=openpyxl.load_workbook(folder/'性能测试结果.xlsx',data_only=True).active
    assert report.max_row==28
    assert {report.cell(i,5).value for i in range(5,29)}=={'/dev/'+plan['disk']}
    hashes=[]
    for p in sorted(folder.rglob('*')):
        if p.is_file() and p.name!='SHA256SUMS.txt':
            hashes.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(folder).as_posix())
    (folder/'SHA256SUMS.txt').write_text('\n'.join(hashes)+'\n',encoding='utf-8')
    archive=folder.parent/(plan['mode']+'_176_20261014_165019.zip')
    with ZipFile(archive,'w',ZIP_DEFLATED) as z:
        for p in sorted(folder.rglob('*')):
            if p.is_file():z.write(p,arcname=folder.name+'/'+p.relative_to(folder).as_posix())
    with ZipFile(archive) as z:
        assert z.testzip() is None
        assert sum(n.endswith('.json') and '/json/' in n for n in z.namelist())==24
    archives.append({'mode':plan['mode'],'zip':str(archive),'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),'files':len(hashes)+1})
verification={'changed_cells':sorted(changes),'changed_zip_parts':changed,'unrelated_values_styles_preserved':True,'direct_mode_unchanged':True,'archives':archives}
(base/'归档及Excel校验.json').write_text(json.dumps(verification,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(verification,ensure_ascii=False))
