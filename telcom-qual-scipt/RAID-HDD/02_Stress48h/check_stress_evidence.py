# -*- coding: utf-8 -*-
"""48h 压力轮证据核对（v2）：dmesg 用 00:09 起的 launch 基线；磁盘健康改用 PD 错误计数（VD 设备无 ATA SMART）。"""
import re
from pathlib import Path

RAW = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261022_48h压力测试配置\raw176_stress")
B = RAW / "baseline"


def norm_lines(p):
    out = []
    for L in p.read_text(errors="replace").splitlines():
        s = re.sub(r"^\[\s*[A-Za-z]{3}\s+\w{3}\s+\d+\s+\d+:\d+:\d+\s+\d{4}\]\s*", "", L)
        s = re.sub(r"^\[\s*[\d.]+\]\s*", "", s).strip()
        if s:
            out.append(s)
    return out


launch = norm_lines(B / "dmesg_launch.txt")
after = norm_lines(B / "dmesg_after.txt")
new = [L for L in after if L not in set(launch)]
print(f"dmesg launch_lines={len(launch)} after_lines={len(after)} new_lines={len(new)}")
bad = [L for L in new if re.search(r"error|fail|critical|reset|timeout|offline", L, re.I)]
print(f"dmesg new 中含 error/fail/critical/reset/timeout/offline 的行数={len(bad)}")
for L in new[:25]:
    print("  +", L[:160])

print("\n=== PD 错误计数 前后 ===")
PAT = re.compile(r"\|\s*65:(\d+)\s*\|\s*\d+\s*\|\s*(\w+)\s*\|")


def pd_errors(p):
    t = p.read_text(errors="replace")
    blocks = re.split(r"(?=^\s*Drive /c1/e65/s\d+)", t, flags=re.M)
    out = {}
    for blk in blocks:
        m = re.search(r"Drive /c1/e65/s(\d+)", blk)
        if not m:
            continue
        slot = int(m.group(1))
        def grab(key):
            mm = re.search(key + r"\s*=\s*(\d+)", blk)
            return int(mm.group(1)) if mm else None
        out[slot] = {
            "media": grab("Media Error Count"),
            "other": grab("Other Error Count"),
            "predictive": grab("Predictive Failure Count"),
            "state": (re.search(r"Drive State\s*=\s*(\S+)", blk).group(1) if re.search(r"Drive State\s*=\s*(\S+)", blk) else None),
        }
    return out


before = pd_errors(B / "pd_before.txt")
final = pd_errors(B / "pd_final.txt")
print("slot  before(media/other/pred)  final  delta")
if not before:
    print("  PD 解析为空，检查 pd_before.txt 结构")
for slot in sorted(before):
    b, f = before[slot], final.get(slot, {})
    delta = {k: (b.get(k), f.get(k)) for k in ("media", "other", "predictive") if b.get(k) != f.get(k)}
    print(f"65:{slot} {b} -> {f} delta={delta or 'none'}")

print("\n=== 终态 VD ===")
print((B / "vd_final.txt").read_text(errors="replace")[:1200])
