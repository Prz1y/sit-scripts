from pathlib import Path
import copy
import json
import re
import shutil
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape
import zipfile
import openpyxl

task = Path(__file__).parent
root = Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
source = next(root.glob('*.xlsx'))
stage = task / 'stage.xlsx'
values = json.loads((task / 'cells.json').read_text(encoding='utf-8'))
backup = task / 'backup'
backup.mkdir(exist_ok=True)
shutil.copy2(source, backup / source.name)
ns = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'
ET.register_namespace('', ns[1:-1])
with zipfile.ZipFile(source) as zin, zipfile.ZipFile(stage) as zstage, zipfile.ZipFile(task / 'final.xlsx', 'w') as zout:
    staged_sheet = ET.fromstring(zstage.read('xl/worksheets/sheet1.xml'))
    staged_cells = {c.attrib['r']: c for c in staged_sheet.iter(ns + 'c')}
    staged_styles = ET.fromstring(zstage.read('xl/styles.xml')).find(ns + 'cellXfs')
    for entry in zin.infolist():
        data = zin.read(entry.filename)
        if entry.filename == 'xl/worksheets/sheet1.xml':
            text = data.decode('utf-8')
            for addr, value in values.items():
                pattern = r'<c\b(?=[^>]*\br="' + addr + r'")[^>]*?(?:/>|>.*?</c>)'
                match = re.search(pattern, text, re.S)
                attrs = dict(staged_cells[addr].attrib)
                attrs['t'] = 'inlineStr'
                attr_text = ' '.join(f'{k}="{v}"' for k, v in attrs.items())
                cell = f'<c {attr_text}><is><t xml:space="preserve">{escape(value)}</t></is></c>'
                if match:
                    text = text[:match.start()] + cell + text[match.end():]
                else:
                    row_number = re.search(r'\d+', addr).group()
                    row_match = re.search(r'<row\b[^>]*\br="' + row_number + r'"[^>]*>.*?</row>', text, re.S)
                    assert row_match, addr
                    insert = row_match.end() - len('</row>')
                    col = openpyxl.utils.cell.column_index_from_string(re.match(r'[A-Z]+', addr).group())
                    for existing in re.finditer(r'<c\b[^>]*\br="([A-Z]+)\d+"', row_match.group()):
                        if openpyxl.utils.cell.column_index_from_string(existing[1]) > col:
                            insert = row_match.start() + existing.start()
                            break
                    text = text[:insert] + cell + text[insert:]
            for row in range(63, 73):
                match = re.search(r'<row\b[^>]*\br="' + str(row) + r'"[^>]*>', text)
                assert match
                header = re.sub(r'\s(?:ht|customHeight)="[^"]*"', '', match.group())
                height = 72 if row == 69 else 54
                header = header[:-1] + f' ht="{height}" customHeight="1">'
                text = text[:match.start()] + header + text[match.end():]
            data = text.encode('utf-8')
        elif entry.filename == 'xl/styles.xml':
            text = data.decode('utf-8')
            original = ET.fromstring(data).find(ns + 'cellXfs')
            count = len(original)
            assert len(staged_styles) >= count
            for i in range(count):
                assert ET.tostring(original[i]) == ET.tostring(staged_styles[i]), i
            additions = ''.join(ET.tostring(c, encoding='unicode') for c in list(staged_styles)[count:])
            text = text.replace('</cellXfs>', additions + '</cellXfs>')
            text = re.sub(r'(<cellXfs\b[^>]*count=")\d+("[^>]*>)', lambda m: m[1] + str(len(staged_styles)) + m[2], text, count=1)
            data = text.encode('utf-8')
        zout.writestr(copy.copy(entry), data)
old = openpyxl.load_workbook(source)
new = openpyxl.load_workbook(task / 'final.xlsx')
assert old.sheetnames == new.sheetnames
assert old.active.merged_cells == new.active.merged_cells
for row in old.active:
    for cell in row:
        addr = cell.coordinate
        if addr in values:
            assert new.active[addr].value == values[addr]
        else:
            assert new.active[addr].value == cell.value
            assert new.active[addr]._style == cell._style
assert list(old._fonts) == list(new._fonts)
assert list(old._fills) == list(new._fills)
with zipfile.ZipFile(source) as a, zipfile.ZipFile(task / 'final.xlsx') as b:
    differences = [n for n in a.namelist() if a.read(n) != b.read(n)]
    assert set(differences) == {'xl/worksheets/sheet1.xml', 'xl/styles.xml'}
shutil.copy2(task / 'final.xlsx', source)
print('Committed 10 Redfish rows: 8 P, 2 Pending; unrelated cells and workbook parts preserved.')
