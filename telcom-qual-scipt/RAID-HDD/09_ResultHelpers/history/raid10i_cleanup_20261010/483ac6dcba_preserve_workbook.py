from pathlib import Path
import re
import zipfile
import copy
import xml.etree.ElementTree as ET
import openpyxl

root = Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
task = Path(__file__).parent
source = next(root.glob('*.xlsx'))
stage = task / 'edited_stage.xlsx'
targets = {'H5', 'G7', 'H7', 'G8', 'G16', 'G52', 'H52'}
a = openpyxl.load_workbook(source)
b = openpyxl.load_workbook(stage)
assert a.sheetnames == b.sheetnames
changes = {c.coordinate for row in a.active for c in row if c.value != b.active[c.coordinate].value}
assert changes == targets, changes
ns = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'
with zipfile.ZipFile(source) as zin, zipfile.ZipFile(task / 'final_verified.xlsx', 'w') as zout:
    for entry in zin.infolist():
        data = zin.read(entry.filename)
        if entry.filename == 'xl/worksheets/sheet1.xml':
            xml = data.decode('utf-8')
            for address in targets:
                pattern = r'<c\b[^>]*\br="' + address + r'"[^>]*(?:/>|>.*?</c>)'
                match = re.search(pattern, xml, flags=re.S)
                assert match, address
                cell = ET.fromstring(match.group())
                for child in list(cell):
                    cell.remove(child)
                cell.attrib.pop('t', None)
                value = b.active[address].value
                attrs = ' '.join(f'{k}="{v}"' for k, v in cell.attrib.items())
                if value is None:
                    replacement = f'<c {attrs}/>'
                else:
                    from xml.sax.saxutils import escape
                    replacement = f'<c {attrs} t="inlineStr"><is><t xml:space="preserve">{escape(value)}</t></is></c>'
                xml = xml[:match.start()] + replacement + xml[match.end():]
            data = xml.encode('utf-8')
        zout.writestr(copy.copy(entry), data)
final = task / 'final_verified.xlsx'
c = openpyxl.load_workbook(final)
for row in a.active:
    for cell in row:
        assert c.active[cell.coordinate].value == b.active[cell.coordinate].value
        assert c.active[cell.coordinate]._style == cell._style
with zipfile.ZipFile(source) as za, zipfile.ZipFile(final) as zc:
    assert za.namelist() == zc.namelist()
    assert [n for n in za.namelist() if za.read(n) != zc.read(n)] == ['xl/worksheets/sheet1.xml']
print('Verified: exactly 7 requested cell changes; all styles and other XLSX parts preserved.')
