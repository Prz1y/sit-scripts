# -*- coding: utf-8 -*-
"""只读统计主用例表结果列（G）分布，并核对锁文件/隐藏行列。"""
from collections import Counter

from openpyxl import load_workbook

SRC = r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx"

wb = load_workbook(SRC, data_only=False)
ws = wb["RAID卡测试用例"]

ws = wb["RAID卡测试用例"]
rows = []
for r in range(2, ws.max_row + 1):
    g = ws.cell(r, 7).value
    item = ws.cell(r, 1).value  # 序号（合并单元格只有首行有值）
    content = ws.cell(r, 3).value
    testitem = ws.cell(r, 2).value
    rows.append((r, item, testitem, content, g))

# 用合并区域把 A 列序号填满每一行
def merged_fill(col):
    fill = {}
    for m in ws.merged_cells.ranges:
        if m.min_col <= col <= m.max_col:
            v = ws.cell(m.min_row, m.min_col).value
            for rr in range(m.min_row, m.max_row + 1):
                fill[rr] = v
    return fill

a_fill = merged_fill(1)
b_fill = merged_fill(2)

print("row | 序号 | 测试项 | 测试内容 | G")
for r, _a, _b, content, g in rows:
    print(f"{r} | {a_fill.get(r)} | {b_fill.get(r)} | {content} | {g!r}")

counts = Counter()
for r, _a, _b, content, g in rows:
    key = "P" if g == "P" else "F" if g == "F" else "NA" if g == "NA" else ("空白" if g in (None, "") else f"其他({g!r})")
    counts[key] += 1
print()
print("结果分布（数据行 2-72，共%d行）: %s" % (len(rows), dict(counts)))
blank_rows = [r for r, _a, _b, _c, g in rows if g in (None, "")]
print("空白行:", blank_rows, "=> 对应测试项:", [(r, a_fill.get(r), b_fill.get(r)) for r in blank_rows])

# 按序号（测试项）汇总
print()
print("按序号汇总：P/NA/空白")
per = {}
for r, _a, _b, _c, g in rows:
    n = a_fill.get(r)
    per.setdefault(n, {"P": 0, "NA": 0, "空白": 0, "F": 0})
    key = "P" if g == "P" else "NA" if g == "NA" else "F" if g == "F" else "空白"
    per[n][key] += 1
for n in sorted(per, key=lambda x: (x is None, x)):
    d = per[n]
    print(f"  序号{n} {b_fill.get([r for r in range(2, ws.max_row+1) if a_fill.get(r)==n][0])}: P={d['P']} NA={d['NA']} F={d['F']} 空白={d['空白']}")

hidden_rows = [r for r, d in ws.row_dimensions.items() if d.hidden]
hidden_cols = [c for c, d in ws.column_dimensions.items() if d.hidden]
print()
print("hidden rows:", hidden_rows, "| hidden cols:", hidden_cols)
print("sheet state:", ws.sheet_state)
print("data validations:", len(ws.data_validations.dataValidation))
