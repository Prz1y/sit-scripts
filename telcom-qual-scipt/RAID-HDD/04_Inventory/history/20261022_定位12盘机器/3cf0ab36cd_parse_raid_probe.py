# -*- coding: utf-8 -*-
"""解析只读探测输出（probe12/probe_controllers 通用）：身份、各控制器型号/卡SN、PD 槽位与状态、VD、活动进程。

用法: python parse_raid_probe.py <probe.txt>
"""
import re
import sys
from pathlib import Path


def sections(lines):
    out = {}
    cur = None
    for L in lines:
        m = re.match(r"^=== (.+?) ===$", L.strip())
        if m:
            cur = m.group(1)
            out.setdefault(cur, [])
            continue
        if cur is not None:
            out[cur].append(L)
    return out


def main(path):
    lines = Path(path).read_text(encoding="utf-8", errors="replace").splitlines()
    sec = sections(lines)
    head = "\n".join(lines[:12])
    print("== 身份 ==")
    for L in sec.get("identity", []):
        if re.search(r"TARGET_SN|QMR|2025|hostname|Linux ", L):
            print("  ", L.strip())
    m = re.search(r"TARGET_SN=(\S+)", head + "\n" + "\n".join(lines))
    print("  SN判定:", m.group(1) if m else "?")

    print("== 控制器 ==")
    text = "\n".join(sec.get("controllers", []))
    for blk in re.split(r"\n--- (c\d) ---\n", text):
        pass
    parts = re.split(r"^--- (c\d) ---$", text, flags=re.M)
    # parts[0] 是前导, 之后 cN, body, cN, body...
    for i in range(1, len(parts), 2):
        c, body = parts[i], parts[i + 1]
        model = re.search(r"Product Name\s+=\s*(.+)", body)
        sn = re.search(r"Serial Number\s+=\s*(.+)", body)
        st = re.search(r"Controller Status\s+=\s*(.+)", body)
        fw = re.search(r"Firmware Version\s+=\s*(.+)", body)
        drv = re.search(r"Driver Version\s+=\s*(.+)", body)
        slots = sorted(set(re.findall(r"^\s*\|\s*(\d+:\d+)\s*\|\s*\d+\s*\|\s*([A-Za-z]+)", body, re.M)),
                       key=lambda t: (int(t[0].split(":")[0]), int(t[0].split(":")[1])))
        states = {}
        for s, stt in slots:
            states.setdefault(s, stt)
        print(f"  /{c}: {model.group(1).strip() if model else '?'} | 卡SN={sn.group(1).strip() if sn else '?'}"
              f" | FW={fw.group(1).strip() if fw else '?'} | 驱动={drv.group(1).strip() if drv else '?'}"
              f" | 状态={st.group(1).strip() if st else '?'}")
        print(f"      PD数={len(states)}: " + ", ".join(f"{k}={v}" for k, v in states.items()))

    print("== 虚拟盘 ==")
    vdtext = "\n".join(sec.get("virtual drives", []))
    vds = re.findall(r"^\s*\|\s*(\d+/\d+)\s*\|\s*(\S+)\s*\|\s*(\S+)\s*\|\s*(\S+)\s*\|\s*(\S*)\s*\|", vdtext, re.M)
    seen = {}
    for dgvd, typ, st, acc, cons in vds:
        seen.setdefault(dgvd, (typ, st, acc, cons))
    if not seen:
        print("  VD=0")
    for k, v in sorted(seen.items()):
        print(f"  VD {k}: {v[0]} {v[1]} access={v[2]} consist={v[3]}")

    print("== 活动 ==")
    act = "\n".join(sec.get("activity", []))
    for key in ("NO_FIO", "NO_DISKWATCH", "NO_DD", "NO_RELATED_PROC", "diskwatch", "fio"):
        for L in act.splitlines():
            if key in L and not L.startswith("COMMAND"):
                print("  ", L.strip())
                break


if __name__ == "__main__":
    main(sys.argv[1])
