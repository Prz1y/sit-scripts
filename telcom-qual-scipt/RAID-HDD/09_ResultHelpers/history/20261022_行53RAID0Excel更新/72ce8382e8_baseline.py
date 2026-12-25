# -*- coding: utf-8 -*-
"""记录更新前基线（行53）：SHA-256、目标单元格原值、行高。"""
import hashlib
import json
from pathlib import Path

import openpyxl

WORK = Path(__file__).resolve().parent
TARGET = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx")
SHEET = "RAID卡测试用例"
ROW = 53

wb = openpyxl.load_workbook(TARGET)
ws = wb[SHEET]
baseline = {
    "workbook": str(TARGET),
    "sha256": hashlib.sha256(TARGET.read_bytes()).hexdigest(),
    "size": TARGET.stat().st_size,
    "values": {f"{c}{ROW}": ws[f"{c}{ROW}"].value for c in "FGH"},
    f"row{ROW}_height": ws.row_dimensions[ROW].height,
}
(WORK / "baseline.json").write_text(json.dumps(baseline, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps(baseline, ensure_ascii=False, indent=2))
