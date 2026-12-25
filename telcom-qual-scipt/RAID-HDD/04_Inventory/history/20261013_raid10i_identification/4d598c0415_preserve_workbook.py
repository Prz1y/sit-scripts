from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree as ET
from xml.sax.saxutils import escape
import re,hashlib,json,os,sys

work=Path(__file__).parent/(sys.argv[1] if len(sys.argv)>1 else '')
project=Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
source=project/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
backup=work/'backup/before.xlsx'
expected=(work/'source_sha256.txt').read_text().strip().lower()
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected
ns={'s':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
def cells(path):
    with ZipFile(path) as z:
        strings=[]
        if 'xl/sharedStrings.xml' in z.namelist():
            strings=[''.join(x.itertext()) for x in ET.fromstring(z.read('xl/sharedStrings.xml'))]
        root=ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
        values={}
        for c in root.findall('.//s:sheetData/s:row/s:c',ns):
            v=c.find('s:v',ns)
            if c.get('t')=='inlineStr': value=''.join(c.find('s:is',ns).itertext())
            elif c.get('t')=='s': value=strings[int(v.text)]
            else: value=v.text if v is not None else None
            values[c.get('r')]=(value,c.get('s'),ET.tostring(c.find('s:f',ns)) if c.find('s:f',ns) is not None else None)
        return values
original=cells(backup)
authored=cells(work/'authored_values.xlsx')
addresses=['G7','H7'] if len(sys.argv)>1 else [f'{c}{r}' for r in (7,8,9) for c in 'FGH']
updates={a:authored[a][0] for a in addresses}
assert updates['G7']=='P' if len(sys.argv)>1 else all(updates[f'G{r}']=='Pending' for r in (7,8,9))
assert original['C7'][0]=='OS下识别测试' and original['C8'][0]=='BMC下识别测试' and original['C9'][0]=='BIOS下识别测试'
part='xl/worksheets/sheet1.xml'
def pattern(a): return re.compile(r'<c\b(?=[^>]*\br="'+a+r'")[^>]*?(?:/>|>.*?</c>)',re.S)
with ZipFile(backup) as z: xml=z.read(part).decode()
for a,v in updates.items():
    matches=list(pattern(a).finditer(xml)); assert len(matches)==1
    old=matches[0].group(); head=old[:old.index('>')].rstrip('/')
    head=re.sub(r'\s+t="[^"]*"','',head)
    new=head+' t="inlineStr"><is><t xml:space="preserve">'+escape(v)+'</t></is></c>'
    xml=xml[:matches[0].start()]+new+xml[matches[0].end():]
stage=work/'preserved_package.xlsx'
with ZipFile(backup) as zin,ZipFile(stage,'w') as zout:
    for info in zin.infolist(): zout.writestr(info,xml.encode() if info.filename==part else zin.read(info.filename))
final=cells(stage)
for a,v in original.items():
    assert final[a][1:]==v[1:],('style/formula changed',a)
    assert final[a][0]==(updates[a] if a in updates else v[0]),('unexpected value',a)
assert final.keys()==original.keys()
with ZipFile(backup) as z0,ZipFile(stage) as z1:
    assert z0.namelist()==z1.namelist()
    changed=[n for n in z0.namelist() if z0.read(n)!=z1.read(n)]
    assert changed==[part]
    x0=z0.read(part).decode(); x1=z1.read(part).decode()
    for a in updates: x0=pattern(a).sub('<CELL '+a+'/>',x0); x1=pattern(a).sub('<CELL '+a+'/>',x1)
    assert x0==x1,'Unrelated worksheet XML changed'
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected,'Concurrent modification'
os.replace(stage,source)
assert cells(source)==final
record={'changed_values':addresses,'styles_unchanged':True,'unrelated_cells_and_package_parts_unchanged':True,'readback':updates,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'backup':str(backup)}
(work/'excel_change_verification.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(record,ensure_ascii=False))
case=project/'3、识别测试'
checked=0
for manifest in case.rglob('SHA256SUMS'):
    for line in manifest.read_text(encoding='utf-8').splitlines():
        digest,name=line.split('  ',1)
        assert hashlib.sha256((manifest.parent/name).read_bytes()).hexdigest()==digest,name
        checked+=1
print('SHA256 manifest entries verified='+str(checked))
