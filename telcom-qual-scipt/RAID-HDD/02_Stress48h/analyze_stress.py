# -*- coding: utf-8 -*-
"""48h 压力测试本地分析：96 点性能汇总 + 前后 dmesg/SMART 差异。"""
import json
import re
import statistics
from collections import Counter
from pathlib import Path

RAW = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261022_48h压力测试配置\raw176_stress")
FORMAL = RAW / "hdd_fio_20261023_000845"
BASE = RAW / "baseline"
NAME = re.compile(r"^multi_(seqread|seqwrite|randread|randwrite)_bs([^_]+)_nj(\d+)_qd(\d+)_(sd[a-z]+)\.json$")
ORDER = ["seqread", "seqwrite", "randread", "randwrite"]


def load(p):
    o = json.loads(p.read_text(encoding="utf-8"))
    jobs = o["jobs"]
    d = jobs[0]["write"] if "_bs" in p.name and p.name.split("_bs")[0].endswith("write") else jobs[0]["read"]
    bw = d.get("bw_bytes") or d.get("bw", 0) * 1024
    return bw / 1e6, d.get("iops", 0), [j.get("error", 0) for j in jobs]


rows, bad = [], []
for f in sorted((FORMAL / "json").glob("*.json")):
    m = NAME.match(f.name)
    if not m:
        continue
    pat, bs, nj, qd, dev = m.groups()
    bw, iops, err = load(f)
    if any(err):
        bad.append(f.name)
    rows.append((pat, bs, int(nj), int(qd), dev, bw, iops))

print(f"JSON={len(list((FORMAL/'json').glob('*.json')))} PARSED={len(rows)} BAD_ERROR={len(bad)}")
keys = sorted({(r[0], r[1], r[2], r[3]) for r in rows}, key=lambda k: (ORDER.index(k[0]), k[2], k[3], k[1]))
print(f"{'pattern':9} {'bs':>4} {'nj':>2} {'qd':>3} {'n':>2} {'minMB/s':>8} {'avgMB/s':>8} {'maxMB/s':>8} {'sumMB/s':>9} {'avgIOPS':>9}")
for k in keys:
    vals = [(r[5], r[6]) for r in rows if (r[0], r[1], r[2], r[3]) == k]
    bws = [v[0] for v in vals]
    ips = [v[1] for v in vals]
    print(f"{k[0]:9} {k[1]:>4} {k[2]:>2} {k[3]:>3} {len(vals):>2} {min(bws):8.2f} {statistics.mean(bws):8.2f} {max(bws):8.2f} {sum(bws):9.1f} {statistics.mean(ips):9.1f}")

print("\n=== dmesg 前后差异 ===")


def dmesg_set(p):
    if not p.exists():
        return set(), 0
    lines = p.read_text(errors="replace").splitlines()
    norm = {re.sub(r"^\[\s*[\d.]+\]\s*", "", re.sub(r"^\S+T\S+\s+\S+\s+", "", L)).strip() for L in lines if L.strip()}
    return norm, len(lines)


before, nb = dmesg_set(BASE / "dmesg_before.txt")
after, na = dmesg_set(BASE / "dmesg_after.txt")
new = sorted(after - before)
print(f"before_lines={nb} after_lines={na} new_unique={len(new)}")
for L in new[:20]:
    print("  +", L[:150])

print("\n=== SMART 关键项 前后 ===")
ATTRS = ["Reallocated_Sector_Ct", "Current_Pending_Sector", "Offline_Uncorrectable", "UDMA_CRC_Error_Count", "Media and Data Integrity Errors", "Error Information Log Entries"]


def smart(path):
    if not path.exists():
        return {}
    t = path.read_text(errors="replace")
    out = {}
    for a in ATTRS:
        m = re.search(re.escape(a) + r"\s+.*?(\d+)\s*$", t, re.M)
        if m:
            out[a] = m.group(1)
    for key in ("Media and Data Integrity Errors", "Error Information Log Entries"):
        m = re.search(re.escape(key) + r":\s+(\d+)", t)
        if m:
            out[key] = m.group(1)
    return out


for d in ("sdb", "sdc", "sdd", "sde"):
    b, a = smart(BASE / f"smart_before_{d}.txt"), smart(BASE / f"smart_after_{d}.txt")
    diff = {k: (b.get(k), a.get(k)) for k in set(b) | set(a) if b.get(k) != a.get(k)}
    print(f"{d}: before={b} after={a} diff={diff or 'none'}")
