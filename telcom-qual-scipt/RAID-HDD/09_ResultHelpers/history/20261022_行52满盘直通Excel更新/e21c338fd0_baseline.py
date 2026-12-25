# -*- coding: utf-8 -*-
"""记录更新前基线：SHA-256、目标单元格原值、行52 行高。"""
import hashlib
import json
from pathlib import Path

import openpyxl

WORK = Path(__file__).resolve().parent
TARGET = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx")
SHEET = "RAID卡测试用例"

wb = openpyxl.load_workbook(TARGET)
ws = wb[SHEET]
baseline = {
    "workbook": str(TARGET),
    "sha256": hashlib.sha256(TARGET.read_bytes()).hexdigest(),
    "size": TARGET.stat().st_size,
    "mtime": TARGET.stat().st_mtime,
    "values": {c: ws[c].value for c in ("F52", "G52", "H52")},
    "row52_height": ws.row_dimensions[52].height,
}
(WORK / "baseline.json").write_text(json.dumps(baseline, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps(baseline, ensure_ascii=False, indent=2))
