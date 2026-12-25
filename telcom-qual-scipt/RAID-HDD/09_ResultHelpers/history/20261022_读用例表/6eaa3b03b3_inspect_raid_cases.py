# -*- coding: utf-8 -*-
"""只读解析主用例表：列出工作表、维度、非空单元格（按行）、合并区域、图片与单元格类型。"""
import hashlib
import json
import sys

from openpyxl import load_workbook

SRC = r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx"


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    out = []
    out.append(f"FILE: {SRC}")
    out.append(f"SHA256: {sha256(SRC)}")
    wb = load_workbook(SRC, data_only=False)
    out.append(f"SHEETS: {wb.sheetnames}")
    for ws in wb.worksheets:
        out.append("")
        out.append(f"=== SHEET: {ws.title} | dims={ws.dimensions} | max_row={ws.max_row} max_col={ws.max_column}")
        out.append(f"merged: {[str(m) for m in ws.merged_cells.ranges]}")
        try:
            out.append(f"images: {len(ws._images)}")
        except Exception as exc:  # noqa: BLE001
            out.append(f"images: <error {exc}>")
        for row in ws.iter_rows():
            cells = []
            for c in row:
                if c.value is None:
                    continue
                val = c.value
                if isinstance(val, str):
                    val = val.replace("\r\n", "\\n").replace("\n", "\\n").replace("\r", "\\n")
                cells.append(f"{c.coordinate}[{c.data_type}]={val!r}")
            if cells:
                out.append(f"R{row[0].row}: " + " | ".join(cells))
    text = "\n".join(out)
    dst = sys.argv[1] if len(sys.argv) > 1 else "cases_dump.txt"
    with open(dst, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"wrote {dst} ({len(text)} chars)")
    print(text[:1500])


if __name__ == "__main__":
    main()
