from pathlib import Path
import copy
import datetime
import hashlib
import html
import io
import json
import os
import re
import shutil
import zipfile
import xml.etree.ElementTree as ET
import openpyxl

root=Path.cwd()
work=Path(__file__).resolve().parent
target=root/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
baseline=json.loads((work/'baseline.json').read_text(encoding='utf-8'))
changes=json.loads((work/'changes.json').read_text(encoding='utf-8'))
assert set(changes)=={f'{c}{r}' for r in [32,33,34] for c in 'FGH'}
assert all(changes[f'G{r}']=='Pending' for r in [32,33,34])
staged=openpyxl.load_workbook(work/'staged.xlsx')
for cell,value in changes.items():assert staged['RAID卡测试用例'][cell].value==value
original=target.read_bytes()
assert hashlib.sha256(original).hexdigest()==baseline['sha256']
before=openpyxl.load_workbook(io.BytesIO(original))
for cell,value in baseline['values'].items():assert before['RAID卡测试用例'][cell].value==value
source=zipfile.ZipFile(io.BytesIO(original))
sheet_path='xl/worksheets/sheet1.xml'
xml=source.read(sheet_path).decode('utf-8')
for cell,value in changes.items():
    pattern=r'<c\b[^>]*\br="'+cell+r'"[^>]*?(?:/>|>.*?</c>)'
    m=re.search(pattern,xml,re.S)
    assert m and '<f' not in m.group(),cell
    attributes=re.match(r'<c\b([^>]*)>',m.group()).group(1).rstrip('/').rstrip()
    attributes=re.sub(r'\s+t="[^"]*"','',attributes)
    replacement='<c'+attributes+' t="inlineStr"><is><t xml:space="preserve">'+html.escape(value,quote=False)+'</t></is></c>'
    xml=xml[:m.start()]+replacement+xml[m.end():]
for r in [32,33,34]:
    xml=re.sub(r'(<row\b[^>]*\br="'+str(r)+r'"[^>]*\bht=)"[^"]*"',r'\g<1>"160"',xml)
buffer=io.BytesIO()
with zipfile.ZipFile(buffer,'w') as dest:
    for entry in source.infolist():
        dest.writestr(copy.copy(entry),xml.encode('utf-8') if entry.filename==sheet_path else source.read(entry.filename))
updated=buffer.getvalue()
newzip=zipfile.ZipFile(io.BytesIO(updated))
assert source.namelist()==newzip.namelist()
assert [n for n in source.namelist() if source.read(n)!=newzip.read(n)]==[sheet_path]
ns={'x':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
def cells(data):
    t=ET.fromstring(data)
    return {c.attrib['r']:ET.tostring(c) for c in t.findall('.//x:sheetData/x:row/x:c',ns)}
old_cells=cells(source.read(sheet_path));new_cells=cells(newzip.read(sheet_path))
assert old_cells.keys()==new_cells.keys()
assert {c for c in old_cells if old_cells[c]!=new_cells[c]}==set(changes)
after=openpyxl.load_workbook(io.BytesIO(updated))
assert before.sheetnames==after.sheetnames
assert all(after['RAID卡测试用例'].row_dimensions[r].height==160 for r in [32,33,34])
for oldsheet in before:
    newsheet=after[oldsheet.title]
    assert str(oldsheet.merged_cells)==str(newsheet.merged_cells)
    for row in oldsheet:
        for oldcell in row:
            cell=newsheet[oldcell.coordinate]
            expected=changes.get(oldcell.coordinate,oldcell.value) if oldsheet.title=='RAID卡测试用例' else oldcell.value
            assert cell.value==expected,(oldsheet.title,cell.coordinate)
            assert cell._style==oldcell._style,(oldsheet.title,cell.coordinate)
pending=work/'verified_pending.xlsx'
pending.write_bytes(updated)
stamp=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
backup=work/(target.stem+'.bak.'+stamp+'.xlsx')
assert not backup.exists()
assert target.read_bytes()==original
shutil.copy2(target,backup)
assert backup.read_bytes()==original
final_target=root/'SAS卡RAID卡测试用例V1.0_20260624_RAID1结果已更新.xlsx'
os.replace(pending,final_target)
assert final_target.read_bytes()==updated
report={'工作簿':str(final_target),'更新单元格':sorted(changes),'更新条目':3,'全部样式保持一致':True,'其他单元格保持一致':True,'其他压缩成员逐字节一致':True,'备份':str(backup),'更新前SHA256':baseline['sha256'],'更新后SHA256':hashlib.sha256(updated).hexdigest()}
(work/'校验结果.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(report,ensure_ascii=False))


