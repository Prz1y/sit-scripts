#!/usr/bin/env python3
"""Collect NVMe fio JSON results into CSV summaries and a report xlsx.

Layout follows the NVMe requirement template: Sheet1 单盘遍历测试数据
(bandwidth block, 4 traversal blocks, mixed block), Sheet2 单盘/多盘测试数据
(4 blocks x combos x disks). Combo tables must stay in sync with nvme_fio_test.sh.
"""
import csv
import glob
import json
import os
import re
import sys

RESULT_DIR = sys.argv[1]
SINGLE_DEV = sys.argv[2] if len(sys.argv) > 2 else ""
MULTI_DISKS = [d for d in (sys.argv[3].split(",") if len(sys.argv) > 3 else []) if d]
MIX_NJ = sys.argv[4] if len(sys.argv) > 4 else "4"
MIX_QD = sys.argv[5] if len(sys.argv) > 5 else "64"

meta = os.path.join(RESULT_DIR, "meta.txt")
if os.path.exists(meta):
    for line in open(meta, encoding="utf-8"):
        if line.startswith("single_dev|"):
            SINGLE_DEV = line.split("|", 1)[1].strip()
        elif line.startswith("multi_disks|"):
            MULTI_DISKS = [d.strip() for d in line.split("|", 1)[1].split(",") if d.strip()]
        elif line.startswith("mix|"):
            parts = line.strip().split("|")
            if len(parts) >= 3:
                MIX_NJ, MIX_QD = parts[1], parts[2]

JSON_DIR = os.path.join(RESULT_DIR, "json")

BS_LIST = ["4k", "8k", "16k", "32k", "64k", "128k", "256k", "512k", "1m"]
NJ_LIST = [1, 2, 4, 8]
QD_LIST = [1, 2, 4, 8, 16, 32, 64, 128, 256]
PATTERNS = [
    ("seqread", "顺序读测试"),
    ("seqwrite", "顺序写测试"),
    ("randread", "随机读测试"),
    ("randwrite", "随机写测试"),
]
MULTI = {
    "seqread": [("4k", 2, 32), ("64k", 2, 32), ("128k", 1, 32), ("128k", 1, 64),
                ("128k", 1, 128), ("128k", 1, 256), ("128k", 1, 512),
                ("256k", 2, 32), ("1m", 2, 32)],
    "seqwrite": [("4k", 2, 32), ("64k", 2, 32), ("128k", 1, 32), ("128k", 1, 64),
                 ("128k", 1, 128), ("128k", 1, 256), ("128k", 1, 512),
                 ("256k", 2, 32), ("1m", 2, 32)],
    "randread": [("4k", 1, 1), ("4k", 1, 32), ("4k", 2, 32), ("4k", 2, 256),
                 ("4k", 4, 32), ("4k", 4, 64), ("4k", 8, 1), ("4k", 8, 32),
                 ("4k", 8, 64), ("4k", 8, 256), ("4k", 16, 64), ("8k", 1, 32),
                 ("8k", 4, 64), ("8k", 8, 1), ("8k", 8, 32), ("8k", 8, 64),
                 ("64k", 2, 32), ("128k", 2, 64), ("256k", 2, 32), ("1m", 2, 32)],
    "randwrite": [("4k", 1, 1), ("4k", 1, 32), ("4k", 2, 32), ("4k", 2, 256),
                  ("4k", 4, 32), ("4k", 4, 64), ("4k", 8, 1), ("4k", 8, 32),
                  ("4k", 8, 64), ("4k", 8, 256), ("4k", 16, 64), ("8k", 1, 32),
                  ("8k", 4, 64), ("8k", 8, 1), ("8k", 8, 32), ("8k", 8, 64),
                  ("64k", 2, 32), ("128k", 2, 64), ("256k", 2, 32), ("1m", 2, 32)],
}
SINGLE_RE = re.compile(r"^single_(seqread|seqwrite|randread|randwrite)_bs(.+)_nj(\d+)_qd(\d+)\.json$")
MULTI_RE = re.compile(r"^multi_(seqread|seqwrite|randread|randwrite)_bs(.+)_nj(\d+)_qd(\d+)_(.+)\.json$")
MIXED_RE = re.compile(r"^mixed_(.+)_r(\d+)\.json$")


def disk_info():
    info = {}
    p = os.path.join(RESULT_DIR, "disks.txt")
    if os.path.exists(p):
        for line in open(p, encoding="utf-8"):
            parts = line.rstrip().split("|")
            if len(parts) >= 2:
                info[parts[0]] = " ".join(parts[1:])
    return info


def lat_block(job, direction):
    """(min, mean, max, p99.99, divisor_to_ms) or None.
    fio json keeps min/mean/max under lat_ns; percentiles only under clat_ns."""
    for key, div in (("lat_ns", 1e6), ("lat_usec", 1e3), ("lat_msec", 1.0)):
        blk = job[direction].get(key)
        if blk:
            pct = job[direction].get("clat_ns", {}).get("percentile", {}).get("99.990000")
            if pct is None:
                pct = job[direction].get("clat_usec", {}).get("percentile", {}).get("99.990000")
            return blk.get("min"), blk.get("mean"), blk.get("max"), pct, div
    return None


def metrics(path, pattern):
    direction = "write" if pattern.endswith("write") else "read"
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        return None
    jobs = data.get("jobs") or []
    if not jobs:
        return None
    try:
        iops = sum(j[direction]["iops"] for j in jobs)
        bw = sum(j[direction]["bw_bytes"] for j in jobs)
        blocks = [b for b in (lat_block(j, direction) for j in jobs) if b]
        mins = [b[0] for b in blocks if b[0] is not None]
        maxs = [b[2] for b in blocks if b[2] is not None]
        if not blocks or not mins or not maxs:
            return None
        div = blocks[0][4]
        if iops > 0:
            lat_avg = sum((b[1] or 0) * j[direction]["iops"]
                          for b, j in zip(blocks, jobs)) / iops
        else:
            lat_avg = sum(b[1] or 0 for b in blocks) / len(blocks)
        pcts = [b[3] for b in blocks if b[3] is not None]
        p9999 = max(pcts) / div if pcts else None
        return {
            "iops": iops,
            "bw_mbs": bw / 1e6,
            "lat_min": min(mins) / div,
            "lat_avg": lat_avg / div,
            "lat_max": max(maxs) / div,
            "lat_p9999": p9999,
        }
    except Exception:
        return None


def mixed_metrics(path):
    try:
        with open(path, encoding="utf-8") as f:
            jobs = json.load(f)["jobs"]
        return {
            "read_iops": sum(j["read"]["iops"] for j in jobs),
            "read_bw": sum(j["read"]["bw_bytes"] for j in jobs) / 1e6,
            "write_iops": sum(j["write"]["iops"] for j in jobs),
            "write_bw": sum(j["write"]["bw_bytes"] for j in jobs) / 1e6,
        }
    except Exception:
        return None


res_single = {}
res_multi = {}
res_mixed = {}
preconds = []
bad = []
for path in sorted(glob.glob(os.path.join(JSON_DIR, "*.json"))):
    base = os.path.basename(path)
    m = SINGLE_RE.match(base)
    if m:
        pattern, bs, nj, qd = m.group(1), m.group(2), int(m.group(3)), int(m.group(4))
        mm = metrics(path, pattern)
        if mm:
            res_single[(pattern, bs, nj, qd)] = mm
        else:
            bad.append(base)
        continue
    m = MULTI_RE.match(base)
    if m:
        pattern, bs, nj, qd, tag = m.groups()
        mm = metrics(path, pattern)
        if mm:
            res_multi[(pattern, bs, int(nj), int(qd), tag)] = mm
        else:
            bad.append(base)
        continue
    m = MIXED_RE.match(base)
    if m:
        mm = mixed_metrics(path)
        if mm:
            res_mixed[(m.group(1), int(m.group(2)))] = mm
        else:
            bad.append(base)
        continue
    if base.startswith("precond_"):
        try:
            with open(path, encoding="utf-8") as f:
                j = json.load(f)["jobs"][0]
            preconds.append((base, round(j["write"]["iops"], 1),
                             round(j["write"]["bw_bytes"] / 1e6, 2)))
        except Exception:
            preconds.append((base, None, None))

P_ORD = {p: i for i, (p, _) in enumerate(PATTERNS)}
B_ORD = {b: i for i, b in enumerate(BS_LIST)}


def lat_cols(m):
    return [round(m["lat_avg"], 3), round(m["lat_min"], 3), round(m["lat_max"], 3),
            round(m["lat_p9999"], 3) if m["lat_p9999"] is not None else ""]


with open(os.path.join(RESULT_DIR, "summary_single.csv"), "w", newline="",
          encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["pattern", "bs", "numjobs", "iodepth", "iops", "bw_MB/s",
                "lat_avg_ms", "lat_min_ms", "lat_max_ms", "lat_99.99th_ms"])
    for (p, bs, nj, qd), m in sorted(res_single.items(),
                                     key=lambda kv: (P_ORD[kv[0][0]], B_ORD[kv[0][1]],
                                                     kv[0][2], kv[0][3])):
        w.writerow([p, bs, nj, qd, round(m["iops"], 1), round(m["bw_mbs"], 2)] + lat_cols(m))

multi_tags = []
for d in MULTI_DISKS:
    t = os.path.basename(d)
    if t not in multi_tags:
        multi_tags.append(t)
with open(os.path.join(RESULT_DIR, "summary_multi.csv"), "w", newline="",
          encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["pattern", "bs", "numjobs", "iodepth", "disk", "iops", "bw_MB/s",
                "lat_avg_ms", "lat_min_ms", "lat_max_ms", "lat_99.99th_ms"])
    for p, _ in PATTERNS:
        for bs, nj, qd in MULTI[p]:
            for t in multi_tags:
                m = res_multi.get((p, bs, nj, qd, t))
                if not m:
                    continue
                w.writerow([p, bs, nj, qd, t, round(m["iops"], 1), round(m["bw_mbs"], 2)]
                           + lat_cols(m))

with open(os.path.join(RESULT_DIR, "summary_mixed.csv"), "w", newline="",
          encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["bs", "ratio_read_pct", "read_iops", "read_bw_MB/s",
                "write_iops", "write_bw_MB/s"])
    for (bs, ratio), m in sorted(res_mixed.items(), key=lambda kv: (B_ORD.get(kv[0][0], 99), kv[0][1])):
        w.writerow([bs, ratio, round(m["read_iops"], 1), round(m["read_bw"], 2),
                    round(m["write_iops"], 1), round(m["write_bw"], 2)])

with open(os.path.join(RESULT_DIR, "summary_precond.csv"), "w", newline="",
          encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["run", "iops", "bw_MB/s"])
    for row in preconds:
        w.writerow(row)

missing = []
for p, _ in PATTERNS:
    for bs in BS_LIST:
        for nj in NJ_LIST:
            for qd in QD_LIST:
                if (p, bs, nj, qd) not in res_single:
                    missing.append("single %s bs=%s nj=%d qd=%d" % (p, bs, nj, qd))
    for bs, nj, qd in MULTI[p]:
        for t in multi_tags:
            if (p, bs, nj, qd, t) not in res_multi:
                missing.append("multi %s %s-%d-%d disk=%s" % (p, bs, nj, qd, t))
with open(os.path.join(RESULT_DIR, "missing_points.txt"), "w", encoding="utf-8") as f:
    if missing:
        f.write("\n".join(missing) + "\n")
print("single points found: %d / %d" % (len(res_single), 9 * 4 * 9 * 4))
print("multi points found: %d / %d"
      % (len(res_multi), sum(len(v) for v in MULTI.values()) * max(len(multi_tags), 1)))
print("mixed points found: %d" % len(res_mixed))
print("bad json files: %d" % len(bad))
print("missing points: %d (see missing_points.txt)" % len(missing))


def build_xlsx(info):
    try:
        from openpyxl import Workbook
        from openpyxl.styles import Font
        from openpyxl.utils import get_column_letter
    except ImportError:
        print("openpyxl not available -> xlsx skipped (CSV summaries are written)")
        return
    wb = Workbook()
    bold = Font(bold=True)

    ws = wb.active
    ws.title = "单盘遍历测试数据"
    ws.column_dimensions["A"].width = 26
    hdr = ["bs"] + ["%d_%d" % (nj, qd) for nj in NJ_LIST for qd in QD_LIST]

    row = 2
    ws.cell(row=row, column=2, value="带宽测试").font = bold
    row += 1
    ws.cell(row=row, column=2, value="bandwidth: bs=128k numjobs=1 iodepth=256")
    row += 1
    for kind, pat in (("read", "seqread"), ("write", "seqwrite")):
        ws.cell(row=row, column=2, value=kind)
        m = res_single.get((pat, "128k", 1, 256))
        if m:
            ws.cell(row=row, column=3, value=round(m["bw_mbs"], 2))
        row += 1
    row += 1

    for p, label in PATTERNS:
        ws.cell(row=row, column=2, value="%s iops:bs_thread_iodepth" % label).font = bold
        row += 1
        for c, v in enumerate(hdr, 1):
            ws.cell(row=row, column=c, value=v).font = bold
        row += 1
        for bs in BS_LIST:
            ws.cell(row=row, column=1, value=bs)
            c = 2
            for nj in NJ_LIST:
                for qd in QD_LIST:
                    m = res_single.get((p, bs, nj, qd))
                    if m:
                        ws.cell(row=row, column=c, value=round(m["iops"], 1))
                    c += 1
            row += 1
        ws.cell(row=row, column=2, value="%s latency:bs_thread_iodepth" % label).font = bold
        row += 1
        for c, v in enumerate(hdr, 1):
            ws.cell(row=row, column=c, value=v).font = bold
        row += 1
        for bs in BS_LIST:
            for kind, key in (("min", "lat_min"), ("avg", "lat_avg"),
                              ("max", "lat_max"), ("99.99th", "lat_p9999")):
                ws.cell(row=row, column=1, value="%s_%s_lat" % (bs, kind))
                c = 2
                for nj in NJ_LIST:
                    for qd in QD_LIST:
                        m = res_single.get((p, bs, nj, qd))
                        if m and m[key] is not None:
                            ws.cell(row=row, column=c, value=round(m[key], 3))
                        c += 1
                row += 1
        row += 1
    for col in range(2, 2 + 36):
        ws.column_dimensions[get_column_letter(col)].width = 9

    ws.cell(row=row, column=2,
            value="混合读写 mixed read|write %s_%s iops" % (MIX_NJ, MIX_QD)).font = bold
    row += 1
    ws.cell(row=row, column=1, value="bs_ratio").font = bold
    ws.cell(row=row, column=2, value="read_%s_%s" % (MIX_NJ, MIX_QD)).font = bold
    ws.cell(row=row, column=3, value="write_%s_%s" % (MIX_NJ, MIX_QD)).font = bold
    row += 1
    for bs in BS_LIST:
        for ratio in (10, 20, 30, 40, 50, 60, 70, 80, 90):
            m = res_mixed.get((bs, ratio))
            if not m:
                continue
            ws.cell(row=row, column=1, value="%s_%d" % (bs, ratio))
            ws.cell(row=row, column=2, value=round(m["read_iops"], 1))
            ws.cell(row=row, column=3, value=round(m["write_iops"], 1))
            row += 1

    ws2 = wb.create_sheet("单盘-多盘测试数据")
    ws2.column_dimensions["A"].width = 34
    row = 1
    for p, label in PATTERNS:
        combos = MULTI[p]
        ws2.cell(row=row, column=1,
                 value="%s (iops / 带宽MB/s / 平均时延ms)" % label).font = bold
        row += 1
        ws2.cell(row=row, column=1, value="disk").font = bold
        c = 2
        for bs, nj, qd in combos:
            ws2.cell(row=row, column=c, value="%s-%d-%d" % (bs, nj, qd)).font = bold
            for k, v in enumerate(("iops", "带宽", "平均时延")):
                ws2.cell(row=row + 1, column=c + k, value=v).font = bold
            c += 3
        row += 2
        if SINGLE_DEV:
            ws2.cell(row=row, column=1,
                     value=("SINGLE %s %s" % (SINGLE_DEV, info.get(SINGLE_DEV, ""))).strip())
            c = 2
            for bs, nj, qd in combos:
                m = res_single.get((p, bs, nj, qd))
                if m:
                    ws2.cell(row=row, column=c, value=round(m["iops"], 1))
                    ws2.cell(row=row, column=c + 1, value=round(m["bw_mbs"], 2))
                    ws2.cell(row=row, column=c + 2, value=round(m["lat_avg"], 3))
                c += 3
            row += 1
        for i, dev in enumerate(MULTI_DISKS, 1):
            tag = os.path.basename(dev)
            ws2.cell(row=row, column=1, value="SSD%d %s %s" % (i, dev, info.get(dev, "")))
            c = 2
            for bs, nj, qd in combos:
                m = res_multi.get((p, bs, nj, qd, tag))
                if m:
                    ws2.cell(row=row, column=c, value=round(m["iops"], 1))
                    ws2.cell(row=row, column=c + 1, value=round(m["bw_mbs"], 2))
                    ws2.cell(row=row, column=c + 2, value=round(m["lat_avg"], 3))
                c += 3
            row += 1
        row += 1
    for col in range(2, 2 + 3 * max(len(MULTI[p]) for p, _ in PATTERNS)):
        ws2.column_dimensions[get_column_letter(col)].width = 10
    out = os.path.join(RESULT_DIR, "NVMe_test_report.xlsx")
    wb.save(out)
    print("xlsx written: %s" % out)


info = disk_info()
build_xlsx(info)
if bad:
    with open(os.path.join(RESULT_DIR, "bad_json_files.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(bad) + "\n")
