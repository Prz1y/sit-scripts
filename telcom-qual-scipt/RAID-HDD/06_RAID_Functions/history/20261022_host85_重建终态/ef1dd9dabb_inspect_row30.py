import sys
from openpyxl import load_workbook

p = r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx"
wb = load_workbook(p, data_only=False)
print("SHEETS:", wb.sheetnames)
ws = wb[wb.sheetnames[0]]
print("DIMS:", ws.dimensions, "MAXROW:", ws.max_row, "MAXCOL:", ws.max_column)
print("MERGED:", [str(r) for r in ws.merged_cells.ranges])

cols = "ABCDEFGH"
for r in (1, 29, 30, 31, 32):
    print("---- row", r)
    for c in cols:
        cell = ws[f"{c}{r}"]
        v = cell.value
        if v is None:
            v = "<None>"
        s = str(v).replace("\n", "\\n")
        print(f"  {c}{r} | type={cell.data_type} | wrap={cell.alignment.wrap_text} | valign={cell.alignment.vertical} | value={s[:200]}")

print("---- H30 detail")
h = ws["H30"]
print("font:", h.font.name, h.font.sz, h.font.bold)
print("align:", h.alignment.horizontal, h.alignment.vertical, h.alignment.wrap_text)
print("border:", h.border.left.style, h.border.right.style, h.border.top.style, h.border.bottom.style)
print("fill:", h.fill.fgColor.rgb if h.fill and h.fill.fgColor else None)
print("height row30:", ws.row_dimensions[30].height, "width H:", ws.column_dimensions["H"].width)
print("raw repr:", repr(h.value))
