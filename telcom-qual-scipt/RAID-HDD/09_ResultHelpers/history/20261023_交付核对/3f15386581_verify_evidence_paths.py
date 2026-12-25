# -*- coding: utf-8 -*-
"""核对主表 F 列证据路径（含多行续写、中文标签、括号注释）。"""
import re
from collections import Counter
from pathlib import Path

import openpyxl

ROOT = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i")
BOOK = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx")

wb = openpyxl.load_workbook(BOOK)
ws = wb["RAID卡测试用例"]
LABEL = re.compile(r"^(补测结论|最新证据|证据|备注)[:：]\s*")

missing, checked = [], 0
for r in range(2, ws.max_row + 1):
    f, g = ws.cell(r, 6).value, ws.cell(r, 7).value
    if not f:
        continue
    base = None
    for raw in str(f).split("\n"):
        line = raw.strip()
        if not line or line.startswith(("（", "(")):
            continue
        line = LABEL.sub("", line).replace("\\", "/").strip("/")
        cand = None
        if base is None:
            base = line
            cand = base
        else:
            if (ROOT / line).exists():
                cand = line
                base = line
            else:
                cand = base + "/" + line
        checked += 1
        if not (ROOT / cand).exists():
            missing.append((r, g, cand))

c = Counter()
for r in range(2, ws.max_row + 1):
    g = ws.cell(r, 7).value
    c["P" if g == "P" else "F" if g == "F" else "NA" if g == "NA" else "blank"] += 1

print("G_DIST", dict(c))
print("F_PATH_CHECKED", checked)
print("MISSING", len(missing))
for r, g, p in missing:
    print(f"  row{r} G={g} -> {p}")
