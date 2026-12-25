# -*- coding: utf-8 -*-
"""汇总 288 个盘级 fio JSON：按 (pattern, bs, nj, qd) 统计 12 盘的单盘最小值/均值/最大值与合计带宽，并做 error 校验。"""
import json
import re
import statistics
import sys
from pathlib import Path

ROOT = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261022_满盘直通性能测试\raw176_raid0\hdd_fio_20261022_203611")
SPEC_MBS = 298.0  # WUH722424ALE604 公开数据表列的持续传输速率上限（MB/s）
PAT_ORDER = ["seqread", "seqwrite", "randread", "randwrite"]
NAME = re.compile(r"^multi_(seqread|seqwrite|randread|randwrite)_bs([^_]+)_nj(\d+)_qd(\d+)_(sd[a-z]+)\.json$")


def load(path):
    obj = json.loads(path.read_text(encoding="utf-8"))
    jobs = obj["jobs"]
    err = [j.get("error", 0) for j in jobs]
    if path.name.split("_bs")[0].endswith("write"):
        d = jobs[0]["write"]
    else:
        d = jobs[0]["read"]
    bw = d.get("bw_bytes")
    if bw is None:
        bw = d.get("bw", 0) * 1024
    return bw / 1e6, d.get("iops", 0), err


def main():
    files = sorted((ROOT / "json").glob("*.json"))
    rows = []
    bad = []
    for f in files:
        m = NAME.match(f.name)
        if not m:
            continue
        pat, bs, nj, qd, dev = m.groups()
        bw, iops, err = load(f)
        if any(e != 0 for e in err):
            bad.append(f.name)
        rows.append((pat, bs, int(nj), int(qd), dev, bw, iops))

    print(f"FILES={len(files)} PARSED={len(rows)} BAD_ERROR={len(bad)}")
    keys = sorted({(r[0], r[1], r[2], r[3]) for r in rows},
                  key=lambda k: (PAT_ORDER.index(k[0]), k[2], k[3], k[1]))
    out = []
    for pat, bs, nj, qd in keys:
        vals = [(r[4], r[5], r[6]) for r in rows if (r[0], r[1], r[2], r[3]) == (pat, bs, nj, qd)]
        bws = [v[1] for v in vals]
        iops = [v[2] for v in vals]
        out.append((pat, bs, nj, qd, len(vals), min(bws), statistics.mean(bws), max(bws),
                    sum(bws), sum(bws) / SPEC_MBS * 100, statistics.mean(iops)))
    hdr = f"{'pattern':9} {'bs':>4} {'nj':>2} {'qd':>3} {'n':>3} {'minMB/s':>8} {'avgMB/s':>8} {'maxMB/s':>8} {'sumMB/s':>9} {'vs298':>6} {'avgIOPS':>9}"
    print(hdr)
    for r in out:
        print(f"{r[0]:9} {r[1]:>4} {r[2]:>2} {r[3]:>3} {r[4]:>3} {r[5]:8.2f} {r[6]:8.2f} {r[7]:8.2f} {r[8]:9.1f} {r[9]:5.1f}% {r[10]:9.1f}")

    seq = [r for r in out if r[0] in ("seqread", "seqwrite")]
    worst = min(seq, key=lambda r: r[5])
    print()
    print(f"SEQ 最差单盘: {worst[0]} {worst[1]} nj{worst[2]} qd{worst[3]} min={worst[5]:.2f} MB/s "
          f"= {worst[5]/SPEC_MBS*100:.1f}% of {SPEC_MBS:.0f}")
    print(f"SEQ 90% 门限 = {SPEC_MBS*0.9:.1f} MB/s；低于门限的点数 = "
          f"{sum(1 for r in seq for v in [r[5]] if v < SPEC_MBS*0.9)}")
    print(f"SEQ 合计峰值 = {max(r[8] for r in seq):.1f} MB/s (12 盘)")

    dst = Path(sys.argv[1]) if len(sys.argv) > 1 else "summary_processed.txt"
    with open(dst, "w", encoding="utf-8") as fh:
        fh.write(hdr + "\n")
        for r in out:
            fh.write(f"{r[0]:9} {r[1]:>4} {r[2]:>2} {r[3]:>3} {r[4]:>3} {r[5]:8.2f} {r[6]:8.2f} {r[7]:8.2f} {r[8]:9.1f} {r[9]:5.1f}% {r[10]:9.1f}\n")
        fh.write(f"\nBAD_ERROR_JSON={len(bad)}\n")
    print("written", dst)


if __name__ == "__main__":
    main()

