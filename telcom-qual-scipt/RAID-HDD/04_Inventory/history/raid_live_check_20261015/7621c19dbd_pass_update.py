from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape
import json, re, hashlib, shutil, os, sys
import openpyxl

base=Path(__file__).parent
plans=json.loads((base/'classification_plan.json').read_text(encoding='utf-8'))
project=Path('D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i')
target=project/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
backup=base/'PASS更新前备份'
if sys.argv[1]=='backup':
    backup.mkdir(exist_ok=False)
    shutil.copy2(target,backup/target.name)
    for p in plans:
        folder=Path(p['folder']);saved=backup/p['mode'];saved.mkdir()
        for name in ('性能测试结果.xlsx','结果说明.md','SHA256SUMS.txt'):
            shutil.copy2(folder/name,saved/name)
        archive=folder.parent/(p['mode']+'_176_20261014_165019.zip')
        shutil.copy2(archive,saved/archive.name)
    print('BACKUP_OK')
    raise SystemExit

original=backup/target.name
assert target.read_bytes()==original.read_bytes(),'Workbook changed during update'
ns={'m':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
with ZipFile(base/'case_values_staged.xlsx') as z:
    strings=[]
    if 'xl/sharedStrings.xml' in z.namelist():
        strings=[''.join(n.itertext()) for n in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si',ns)]
    root=ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
    staged={c.attrib['r']:c for c in root.findall('.//m:c',ns)}
    for p in plans:
        c=staged['G'+str(p['row'])];v=c.find('m:v',ns)
        value=strings[int(v.text)] if c.attrib.get('t')=='s' else ''.join(c.find('m:is',ns).itertext()) if c.attrib.get('t')=='inlineStr' else v.text
        assert value=='P'
cells={f'{c}{p["row"]}' for p in plans for c in 'GH'}
with ZipFile(original) as zin:
    old=zin.read('xl/worksheets/sheet1.xml').decode('utf-8');new=old
    for addr in cells:
        pattern=r'<c\b(?=[^>]*\br="'+addr+r'")(?:[^>]*/>|[^>]*>.*?</c>)'
        matches=list(re.finditer(pattern,new,re.S));assert len(matches)==1
        node=matches[0].group();attrs=re.match(r'<c\b([^>]*?)(?:/?>)',node).group(1).rstrip('/')
        attrs=re.sub(r'\s+t="[^"]*"','',attrs)
        value='P' if addr.startswith('G') else ''
        replacement='<c'+attrs+' t="inlineStr"><is><t>'+escape(value)+'</t></is></c>' if value else '<c'+attrs+'/>'
        new=new[:matches[0].start()]+replacement+new[matches[0].end():]
    def strip(xml):
        for addr in cells:
            xml=re.sub(r'<c\b(?=[^>]*\br="'+addr+r'")(?:[^>]*/>|[^>]*>.*?</c>)','',xml,flags=re.S)
        return xml
    assert strip(old)==strip(new)
    final=base/'pass_verified.xlsx'
    with ZipFile(final,'w',ZIP_DEFLATED) as zout:
        for info in zin.infolist():zout.writestr(info,new.encode('utf-8') if info.filename=='xl/worksheets/sheet1.xml' else zin.read(info.filename))
a=openpyxl.load_workbook(original);b=openpyxl.load_workbook(final)
changes=[]
for s in a:
    for row in s:
        for c in row:
            d=b[s.title][c.coordinate];assert c._style==d._style
            if c.value!=d.value:changes.append(c.coordinate)
assert set(changes)==cells
os.replace(final,target)
result=[]
for p in plans:
    folder=Path(p['folder'])
    text=(folder/'结果说明.md').read_text(encoding='utf-8')
    text=re.sub(r'- 完整用例判定：.*\n','- 用例判定：PASS（按用户确认）。\n',text)
    (folder/'结果说明.md').write_text(text,encoding='utf-8')
    for extra in folder.glob('*.inspect.ndjson'):
        saved=base/'报告生成辅助文件'/('PASS_'+p['mode']+'_'+extra.name)
        shutil.move(extra,saved)
    wb=openpyxl.load_workbook(folder/'性能测试结果.xlsx',data_only=True)
    assert 'SPEC' not in wb.active['A2'].value and 'PASS' in wb.active['A2'].value
    lines=[hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.relative_to(folder).as_posix() for f in sorted(folder.rglob('*')) if f.is_file() and f.name!='SHA256SUMS.txt']
    (folder/'SHA256SUMS.txt').write_text('\n'.join(lines)+'\n',encoding='utf-8')
    archive=folder.parent/(p['mode']+'_176_20261014_165019.zip')
    with ZipFile(archive,'w',ZIP_DEFLATED) as z:
        for f in sorted(folder.rglob('*')):
            if f.is_file():z.write(f,arcname=folder.name+'/'+f.relative_to(folder).as_posix())
    with ZipFile(archive) as z:
        assert z.testzip() is None
        assert sum('/json/' in n and n.endswith('.json') for n in z.namelist())==24
        for line in lines:
            digest,name=line[:64],line[66:]
            assert hashlib.sha256(z.read(folder.name+'/'+name)).hexdigest()==digest
    result.append({'mode':p['mode'],'zip':str(archive),'files':len(lines)+1,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest()})
(base/'PASS更新校验.json').write_text(json.dumps({'changed_cells':sorted(changes),'styles_unchanged':True,'archives':result},ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'changed_cells':sorted(changes),'zip_crc_and_sha256':'PASS','archives':result},ensure_ascii=False))
