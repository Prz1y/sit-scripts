from pathlib import Path
import datetime
import copy
import html
import io
import json
import os
import re
import shutil
import zipfile
import xml.etree.ElementTree as ET
import openpyxl

root = Path.cwd()
work = root / 'outputs/20261016_host85_第9项用例更新'
target = root / 'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
changes = json.loads((work / 'changes.json').read_text(encoding='utf-8'))
staged = openpyxl.load_workbook(work / 'staged.xlsx')
for cell, value in changes.items():
    assert staged['RAID卡测试用例'][cell].value == value, cell
before_book = openpyxl.load_workbook(target)
before_sheet = before_book['RAID卡测试用例']
assert before_sheet['C26'].value == '硬盘定位功能、状态设置功能测试'
assert before_sheet['G26'].value == 'P'
assert set(changes) == {'F26', 'G26', 'H26'}
timestamp = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d_%H%M%S')
original_bytes = target.read_bytes()
existing = sorted(target.parent.glob(target.stem + '.bak.*_第9项补测更新前.xlsx'))
backup = next((p for p in reversed(existing) if p.read_bytes() == original_bytes), None)
if backup is None:
    backup = target.with_name(target.stem + '.bak.' + timestamp + '_第9项补测更新前.xlsx')
    assert not backup.exists()
    shutil.copy2(target, backup)
source = zipfile.ZipFile(io.BytesIO(original_bytes))
sheet_path = 'xl/worksheets/sheet1.xml'
xml = source.read(sheet_path).decode('utf-8')
for cell, value in changes.items():
    pattern = r'<c\b[^>]*\br="' + re.escape(cell) + r'"[^>]*?(?:/>|>.*?</c>)'
    match = re.search(pattern, xml, flags=re.S)
    assert match, cell
    old = match.group()
    assert '<f' not in old, cell
    opening = re.match(r'<c\b([^>]*)>', old).group(1).rstrip('/').rstrip()
    opening = re.sub(r'\s+t="[^"]*"', '', opening)
    replacement = '<c' + opening + ' t="inlineStr"><is><t xml:space="preserve">' + html.escape(value, quote=False) + '</t></is></c>'
    xml = xml[:match.start()] + replacement + xml[match.end():]
buffer = io.BytesIO()
with zipfile.ZipFile(buffer, 'w') as destination:
    for entry in source.infolist():
        data = xml.encode('utf-8') if entry.filename == sheet_path else source.read(entry.filename)
        destination.writestr(copy.copy(entry), data)
updated_bytes = buffer.getvalue()
updated_zip = zipfile.ZipFile(io.BytesIO(updated_bytes))
assert source.namelist() == updated_zip.namelist()
changed_parts = [name for name in source.namelist() if source.read(name) != updated_zip.read(name)]
assert changed_parts == [sheet_path], changed_parts
ns = {'x': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
old_tree = ET.fromstring(source.read(sheet_path))
new_tree = ET.fromstring(updated_zip.read(sheet_path))
old_cells = {c.attrib['r']: ET.tostring(c) for c in old_tree.findall('.//x:sheetData/x:row/x:c', ns)}
new_cells = {c.attrib['r']: ET.tostring(c) for c in new_tree.findall('.//x:sheetData/x:row/x:c', ns)}
assert old_cells.keys() == new_cells.keys()
changed_cells = {cell for cell in old_cells if old_cells[cell] != new_cells[cell]}
assert changed_cells == set(changes), changed_cells
after_book = openpyxl.load_workbook(io.BytesIO(updated_bytes))
after_sheet = after_book['RAID卡测试用例']
assert before_book.sheetnames == after_book.sheetnames
for row in before_sheet:
    for old_cell in row:
        new_cell = after_sheet[old_cell.coordinate]
        expected = changes.get(old_cell.coordinate, old_cell.value)
        assert new_cell.value == expected, old_cell.coordinate
        assert new_cell._style == old_cell._style, old_cell.coordinate
assert after_sheet['G26'].value == 'F'
assert str(before_sheet.merged_cells) == str(after_sheet.merged_cells)
pending = work / 'verified_pending.xlsx'
pending.write_bytes(updated_bytes)
os.replace(pending, target)
assert target.read_bytes() == updated_bytes
report = {'备份': str(backup), '工作簿': str(target), '修改单元格': sorted(changed_cells),
          '其余压缩成员逐字节一致': True, '其余单元格值及全部样式保持一致': True,
          '更新结果': 'G26：P 改为 F'}
(work / '校验结果.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps(report, ensure_ascii=False, indent=2))
