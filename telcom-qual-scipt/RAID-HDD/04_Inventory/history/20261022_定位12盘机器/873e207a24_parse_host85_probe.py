# -*- coding: utf-8 -*-
"""解析 host85 只读探测输出：每个控制器的型号、状态、物理盘槽位与数量。"""
import re
from pathlib import Path

p = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261021_host85_手动拔盘\probe_controllers_20261022_1745.txt")
lines = p.read_text(encoding="utf-8", errors="replace").splitlines()

start = next(i for i, L in enumerate(lines) if L.strip() == "=== controllers ===")
end = next(i for i, L in enumerate(lines) if L.strip() == "=== pysical drive counts ===")
block = lines[start:end]

sections = {}
cur = None
for L in block:
    m = re.match(r"^--- /(c\d) ---$", L.strip())
    if m:
        cur = m.group(1)
        sections[cur] = []
        continue
    if cur:
        sections[cur].append(L)

for c, body in sections.items():
    text = "\n".join(body)
    model = re.search(r"Product Name\s+=\s*(.+)", text)
    serial = re.search(r"Serial Number\s+=\s*(.+)", text)
    status = re.search(r"^\s*Status\s+=\s*(.+)", text, re.M)
    slots = sorted(set(re.findall(r"^\s*\|\s*(\d+:\d+)\s*\|", text, re.M)),
                   key=lambda s: (int(s.split(":")[0]), int(s.split(":")[1])))
    states = re.findall(r"^\s*\|\s*(\d+:\d+)\s*\|\s*\d+\s*\|\s*([A-Za-z]+)\s*\|", text, re.M)
    print(f"/{c}: {model.group(1).strip() if model else '?'} | ctrl_status={status.group(1).strip() if status else '?'} "
          f"| cardSN={serial.group(1).strip() if serial else '?'}")
    print(f"     PD slots ({len(slots)}): {', '.join(slots)}")
    if states:
        uniq = {}
        for s, st in states:
            uniq.setdefault(s, st)
        print("     slot states:", ", ".join(f"{k}={v}" for k, v in sorted(uniq.items(), key=lambda kv: (int(kv[0].split(':')[0]), int(kv[0].split(':')[1])))))
