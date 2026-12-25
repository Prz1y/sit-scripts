from pathlib import Path
from zipfile import ZipFile
from xml.sax.saxutils import escape
from openpyxl import load_workbook
import hashlib, json, re, os, sys

source = Path(sys.argv[1])
work = Path(sys.argv[2])
backup = work / 'backup' / (source.stem + '.before.xlsx')
expected = (work / 'source_sha256.txt').read_text().strip().lower()
assert hashlib.sha256(source.read_bytes()).hexdigest() == expected, 'Source changed since backup'
authored = load_workbook(work / 'authored_values.xlsx', data_only=False)
original = load_workbook(backup, data_only=False)
updates = {a: authored.worksheets[0][a].value for a in ('F3','G3','H3','F4','G4','H4')}
assert updates['G3'] == updates['G4'] == 'P'
assert original.worksheets[0]['C3'].value == '操作系统安装'
assert original.worksheets[0]['C4'].value == 'iommu配置'
part = 'xl/worksheets/sheet1.xml'
with ZipFile(backup) as z:
    xml = z.read(part).decode('utf-8')

def pattern(a):
    return re.compile(r'<c\b(?=[^>]*\br="' + a + r'")[^>]*?(?:/>|>.*?</c>)', re.S)

for a, value in updates.items():
    matches = list(pattern(a).finditer(xml))
    assert len(matches) == 1, (a, len(matches))
    old = matches[0].group()
    head = old[:old.index('>')].rstrip('/')
    head = re.sub(r'\s+t="[^"]*"', '', head)
    if a == 'G4':
        s = original.worksheets[0]['G3'].style_id
        head = re.sub(r'\s+s="[^"]*"', '', head) + f' s="{s}"'
    new = head + ' t="inlineStr"><is><t xml:space="preserve">' + escape(value) + '</t></is></c>'
    xml = xml[:matches[0].start()] + new + xml[matches[0].end():]

stage = work / 'preserved_package.xlsx'
with ZipFile(backup) as zin, ZipFile(stage, 'w') as zout:
    for info in zin.infolist():
        zout.writestr(info, xml.encode('utf-8') if info.filename == part else zin.read(info.filename))

# Verify values, styles, merges and all unaffected package parts before publishing.
final = load_workbook(stage, data_only=False)
assert final.sheetnames == original.sheetnames
s0, s1 = original.worksheets[0], final.worksheets[0]
assert set(map(str, s0.merged_cells.ranges)) == set(map(str, s1.merged_cells.ranges))
changes = []
for r in range(1, s0.max_row + 1):
    for c in range(1, s0.max_column + 1):
        b, a = s0.cell(r,c), s1.cell(r,c)
        if b.value != a.value:
            assert a.coordinate in updates, a.coordinate
            assert a.value == updates[a.coordinate]
            changes.append(a.coordinate)
        if b.style_id != a.style_id:
            assert a.coordinate == 'G4' and a.style_id == s0['G3'].style_id
for a, value in updates.items():
    assert s1[a].value == value
with ZipFile(backup) as z0, ZipFile(stage) as z1:
    assert z0.namelist() == z1.namelist()
    changed_parts = [n for n in z0.namelist() if z0.read(n) != z1.read(n)]
    assert changed_parts == [part], changed_parts
    x0, x1 = z0.read(part).decode('utf-8'), z1.read(part).decode('utf-8')
    for a in updates:
        x0 = pattern(a).sub(f'<CELL {a}/>', x0)
        x1 = pattern(a).sub(f'<CELL {a}/>', x1)
    assert x0 == x1, 'Unrelated worksheet XML changed'
assert hashlib.sha256(source.read_bytes()).hexdigest() == expected, 'Concurrent source modification'
os.replace(stage, source)
reopened = load_workbook(source, data_only=False)
assert reopened.worksheets[0]['G3'].value == reopened.worksheets[0]['G4'].value == 'P'
record = {'changed_values': changes, 'changed_style': ['G4'], 'changed_package_parts': changed_parts,
          'verified_results': {'G3': 'P', 'G4': 'P'}, 'backup': str(backup),
          'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()}
(work / 'excel_change_verification.json').write_text(json.dumps(record, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps(record, ensure_ascii=False))
