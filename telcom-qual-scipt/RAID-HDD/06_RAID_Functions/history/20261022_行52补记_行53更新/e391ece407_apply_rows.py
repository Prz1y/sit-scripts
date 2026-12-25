# -*- coding: utf-8 -*-
"""多行写入：zip 层定点替换若干行的单元格并调整行高，其余字节保持一致。

changes.json:
{"rows": [{"row": 52, "cells": {"H52": "..."}, "height": 160},
          {"row": 53, "cells": {"F53": "...", "G53": "P", "H53": "..."},
           "style_override": {"G53": "11"}, "height": 160}]}
baseline.json: sha256 + values(全部目标单元格) + rowN_height

用法: python apply_rows.py [--dry-run]
"""
import copy
import datetime
import hashlib
import html
import io
import json
import os
import re
import shutil
import sys
import zipfile
from pathlib import Path

import openpyxl

WORK = Path(__file__).resolve().parent
TARGET = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx")
SHEET = "RAID卡测试用例"
SHEET_PATH = "xl/worksheets/sheet1.xml"

CHANGES = json.loads((WORK / "changes.json").read_text(encoding="utf-8"))
BASE = json.loads((WORK / "baseline.json").read_text(encoding="utf-8"))
dry = "--dry-run" in sys.argv

ALL_CELLS = {}
for spec in CHANGES["rows"]:
    ALL_CELLS.update(spec["cells"])

original = TARGET.read_bytes()
if hashlib.sha256(original).hexdigest() != BASE["sha256"]:
    raise SystemExit("目标文件已被其他进程修改，SHA 不匹配，停止：" + hashlib.sha256(original).hexdigest())

before = openpyxl.load_workbook(io.BytesIO(original))
ws_before = before[SHEET]
for cell, value in BASE["values"].items():
    assert ws_before[cell].value == value, (cell, ws_before[cell].value, value)
for spec in CHANGES["rows"]:
    key = "row%d_height" % spec["row"]
    assert ws_before.row_dimensions[spec["row"]].height == BASE[key], (spec["row"], BASE[key])

src = zipfile.ZipFile(io.BytesIO(original))
xml = src.read(SHEET_PATH).decode("utf-8")

for spec in CHANGES["rows"]:
    for cell, value in spec["cells"].items():
        pattern = r"<c\b[^>]*\br=\"" + cell + r"\"[^>]*?(?:/>|>.*?</c>)"
        m = re.search(pattern, xml, re.S)
        assert m, cell
        tag = m.group()
        assert "<f" not in tag, cell
        attrs = re.match(r"<c\b([^>]*)>", tag).group(1).rstrip("/").rstrip()
        attrs = re.sub(r'\s+t="[^"]*"', "", attrs)
        override = spec.get("style_override", {}).get(cell)
        if override:
            attrs = re.sub(r'\ss="[^"]*"', "", attrs) + ' s="' + override + '"'
        new = '<c' + attrs + ' t="inlineStr"><is><t xml:space="preserve">' + html.escape(value, quote=False) + "</t></is></c>"
        xml = xml[: m.start()] + new + xml[m.end():]
    row = str(spec["row"])
    xml, n = re.subn(r'(<row\b[^>]*\br="' + row + r'"[^>]*\bht=)"[^"]*"', r'\g<1>"' + str(spec["height"]) + '"', xml)
    assert n == 1, (row, n)

buf = io.BytesIO()
with zipfile.ZipFile(buf, "w") as dest:
    for entry in src.infolist():
        dest.writestr(copy.copy(entry), xml.encode("utf-8") if entry.filename == SHEET_PATH else src.read(entry.filename))
updated = buf.getvalue()

newzip = zipfile.ZipFile(io.BytesIO(updated))
assert src.namelist() == newzip.namelist()
assert [n for n in src.namelist() if src.read(n) != newzip.read(n)] == [SHEET_PATH]

after = openpyxl.load_workbook(io.BytesIO(updated))
ws_after = after[SHEET]
for cell, value in ALL_CELLS.items():
    assert ws_after[cell].value == value, (cell, ws_after[cell].value)
for spec in CHANGES["rows"]:
    assert ws_after.row_dimensions[spec["row"]].height == spec["height"]

for name in before.sheetnames:
    ob, oa = before[name], after[name]
    assert str(ob.merged_cells) == str(oa.merged_cells), name
    for row in ob.iter_rows():
        for oc in row:
            ac = oa[oc.coordinate]
            if name == SHEET and oc.coordinate in ALL_CELLS:
                continue
            assert ac.value == oc.value, (name, oc.coordinate, oc.value, ac.value)
            assert ac._style == oc._style, (name, oc.coordinate, oc._style, ac._style)
assert ws_after.column_dimensions["F"].hidden is True

report = {
    "update": CHANGES.get("update", "rows"),
    "rows": [{"row": s["row"], "cells": list(s["cells"])} for s in CHANGES["rows"]],
    "others_unchanged": True,
    "styles_unchanged": True,
    "zip_members_only_sheet1": True,
    "sha_before": BASE["sha256"],
    "sha_after": hashlib.sha256(updated).hexdigest(),
}
if dry:
    (WORK / "dry_run_result.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False))
    raise SystemExit(0)

stamp = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime("%Y%m%d_%H%M%S")
backup = WORK / (TARGET.stem + ".bak." + stamp + ".xlsx")
assert not backup.exists()
assert TARGET.read_bytes() == original
shutil.copy2(TARGET, backup)
assert backup.read_bytes() == original
pending = WORK / "staged_final.xlsx"
pending.write_bytes(updated)
os.replace(pending, TARGET)
assert TARGET.read_bytes() == updated
report["backup"] = str(backup)
(WORK / "校验结果.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps(report, ensure_ascii=False))
