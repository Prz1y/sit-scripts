# -*- coding: utf-8 -*-
"""为 host85 重建终态在 10i 用例表行30 H 列追加一行备注（先备份，再校验）。"""
import hashlib
import shutil
from datetime import datetime

from openpyxl import load_workbook

SRC = r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\SAS卡RAID卡测试用例V1.0_20260624.xlsx"
NOTE = "10-22 重建完成 VD0 回 Optl"
OUT_DIR = r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261022_host85_重建终态"
REPORT = OUT_DIR + r"\edit_report.md"


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


lines = []
ts = datetime.now().strftime("%Y%m%d_%H%M%S")
bak = SRC.replace(".xlsx", f".bak_{ts}.xlsx")
shutil.copy2(SRC, bak)
lines.append(f"备份: {bak}")
lines.append(f"原文件 sha256: {sha(SRC)}  大小={__import__('os').path.getsize(SRC)}")
lines.append(f"备份   sha256: {sha(bak)}  大小={__import__('os').path.getsize(bak)}")

wb = load_workbook(SRC, data_only=False)
ws = wb[wb.sheetnames[0]]
old = ws["H30"].value
lines.append("改前 H30 行数=%d 字符数=%d" % (len(str(old).split("\n")), len(str(old))))
assert NOTE not in str(old), "备注已存在，避免重复追加"

new_val = str(old) + "\n" + NOTE
ws["H30"] = new_val
ws["H30"].alignment = ws["H30"].alignment.copy(wrap_text=True)
ws.row_dimensions[30].height = (ws.row_dimensions[30].height or 134.25) + 15.75
wb.save(SRC)
lines.append("改后 H30 行数=%d 字符数=%d，行高=%s" % (len(new_val.split("\n")), len(new_val), ws.row_dimensions[30].height))

# 校验：重开文件，逐格比对备份与成品的差异（应只有 H30 与行高变化）
w2 = load_workbook(SRC, data_only=False)
s2 = w2[w2.sheetnames[0]]
b2 = load_workbook(bak, data_only=False)
sb = b2[b2.sheetnames[0]]

diff = []
for row in s2.iter_rows(min_row=1, max_row=max(s2.max_row, sb.max_row), max_col=8):
    for c in row:
        ov = sb[c.coordinate].value
        if ov != c.value:
            diff.append(c.coordinate)
lines.append("差异单元格: %s" % (diff or "无"))
lines.append("H30 末行: %r" % (str(s2['H30'].value).split("\n")[-1],))
lines.append("H30 含目标备注: %s" % (NOTE in str(s2['H30'].value),))
lines.append("sheetnames: 改前=%s 改后=%s" % (b2.sheetnames, w2.sheetnames))
lines.append("尺寸: 改前=%s 改后=%s" % (sb.dimensions, s2.dimensions))
lines.append("G30=%r  A/B 合并保留: A27:A31 in merged=%s" % (s2['G30'].value, 'A27:A31' in [str(r) for r in s2.merged_cells.ranges]))
lines.append("成品 sha256: %s  大小=%d" % (sha(SRC), __import__('os').path.getsize(SRC)))

with open(REPORT, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print("OK", REPORT)
