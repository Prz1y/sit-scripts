#!/usr/bin/env python3
"""Collect fio JSON results into CSV summaries and a report xlsx.

Combo tables below are fallbacks for historical HDD results. New runs load
their actual configured combinations from meta.txt.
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

# meta.txt overrides argv labels when regenerating an existing result dir
meta = os.path.join(RESULT_DIR, "meta.txt")
if os.path.exists(meta):
    for line in open(meta, encoding="utf-8"):
        if line.startswith("single_dev|"):
            SINGLE_DEV = line.split("|", 1)[1].strip()
        elif line.startswith("multi_disks|"):
            MULTI_DISKS = [d.strip() for d in line.split("|", 1)[1].split(",") if d.strip()]

JSON_DIR = os.path.join(RESULT_DIR, "json")

BS_LIST = ["4k", "8k", "16k", "32k", "64k", "128k", "256k", "1m"]
NJ_LIST = [1, 2, 4, 8]
QD_LIST = [1, 2, 4, 8, 16, 32, 64, 128, 256]
PATTERNS = [
    ("seqread", "Sequential Read"),
    ("seqwrite", "Sequential Write"),
    ("randread", "Random Read"),
    ("randwrite", "Random Write"),
]
MULTI = {
    "seqread": [("4k", 2, 32), ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
    "seqwrite": [("4k", 2, 32), ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
    "randread": [("4k", 1, 1), ("4k", 1, 4), ("4k", 1, 8), ("4k", 1, 16),
                 ("4k", 1, 32), ("4k", 2, 32), ("8k", 1, 1), ("8k", 1, 32),
                 ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
    "randwrite": [("4k", 1, 1), ("4k", 2, 32), ("64k", 2, 32), ("256k", 2, 32), ("1m", 2, 32)],
}
RUN_SINGLE = bool(SINGLE_DEV)
if os.path.exists(meta):
    for line in open(meta, encoding="utf-8"):
        key, _, value = line.strip().partition("|")
        if key == "run_single":
            RUN_SINGLE = value == "1"
        elif key.startswith("multi_") and key[6:] in MULTI:
            MULTI[key[6:]] = [(b, int(n), int(q)) for b, n, q in
                              (combo.split(":") for combo in value.split())]
SINGLE_RE = re.compile(r"^single_(seqread|seqwrite|randread|randwrite)_bs(.+)_nj(\d+)_qd(\d+)\.json$")
MULTI_RE = re.compile(r"^multi_(seqread|seqwrite|randread|randwrite)_bs(.+)_nj(\d+)_qd(\d+)_(.+)\.json$")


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
    """Return (min, mean, max, p99.99, divisor_to_ms) or None.
    fio json keeps min/mean/max under lat_ns; percentiles only exist under
    clat_ns, so 99.99th is read from clat_ns.percentile."""
    for key, div in (("lat_ns", 1e6), ("lat_usec", 1e3), ("lat_msec", 1.0)):
        blk = job[direction].get(key)
        if blk:
            pct = job[direction].get("clat_ns", {}).get("percentile", {}).get("99.990000")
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
    if not jobs or any(j.get("error", -1) != 0 for j in jobs):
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
        # group_reporting normally yields one merged entry; with per-job
        # entries instead, max() of percentiles is an upper bound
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


res_single = {}
res_multi = {}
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

# expected-vs-found evidence for the run gate
missing = []
for p, _ in PATTERNS:
    if RUN_SINGLE:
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
print("single points found: %d / %d" % (len(res_single), 8 * 4 * 9 * 4 if RUN_SINGLE else 0))
print("multi points found: %d / %d"
      % (len(res_multi), sum(len(v) for v in MULTI.values()) * max(len(multi_tags), 1)))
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
    ws.title = "单盘测试数据"
    ws.column_dimensions["A"].width = 24
    row = 2
    for p, label in PATTERNS:
        hdr = ["bs"] + ["%d_%d" % (nj, qd) for nj in NJ_LIST for qd in QD_LIST]
        ws.cell(row=row, column=1, value="%s IOPS" % label).font = bold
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
        ws.cell(row=row, column=1,
                value="%s latency ms (min/avg/max/99.99th)" % label).font = bold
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

    ws2 = wb.create_sheet("单盘-多盘测试数据")
    ws2.column_dimensions["A"].width = 32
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
            ws2.cell(row=row, column=1,
                     value="HDD%d %s %s" % (i, dev, info.get(dev, "")))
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
    out = os.path.join(RESULT_DIR, "HDD_test_report.xlsx")
    wb.save(out)
    print("xlsx written: %s" % out)


info = disk_info()
build_xlsx(info)
if bad:
    with open(os.path.join(RESULT_DIR, "bad_json_files.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(bad) + "\n")
