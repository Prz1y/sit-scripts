#!/usr/bin/env python3
"""Fill the energy-consumption test record template automatically.

Inputs:
  --director  ssj director.log (level timeline; Chinese-locale Java timestamps)
  --bmc       bmc_*.csv        (from 59, test59/logs)
  --nvme      nvme_temps_*.csv (from 59, test59/logs)
  --laptop    laptop_*.csv     (WT310E power + TEMPerX232 temp, laptop/logs)
  --template  the xlsx template (default: the 2024-04 record template)

Per test case: within each load-level window, use the LAST --sample-secs
seconds (stabilize 30 min + collect 10 min) and take the MAXIMUM of each
metric. Idle column = the Active Idle interval. Writes a filled copy
(template itself untouched) and prints the per-level summary + verdict.

Row mapping (Sheet1):
   4 Intel Temp        X232 outer probe (intake air); fallback bmc fb_inlet_c
   5 CPU0 Temp         bmc cpu0_c
   6 CPU1 Temp         bmc cpu1_c
   7 CPU Temp          max(cpu0_c, cpu1_c)
   8 DIMM power        bmc mem_pwr
   9 HDD/SSD Temp      max over all nvme columns
  10/11 NIC/GPU Temp   '/'
  12-17 Fan0-5(duty)   fan1..fan6 rpm (BMC exposes RPM only)
  18 BMC输出功率       max(psu1_pout + psu2_pout, row-wise)
  19 BMC输入功率       max(psu1_pin + psu2_pin, row-wise)
  20 功率计输入功率    wt_p_w (WT310E)
  B22 = PSU rating, B23 = 是/否, B24 = PASS/FAIL
"""
import argparse
import csv
import datetime
import os
import re
import shutil
import sys

from openpyxl import load_workbook

TS_FMT = "%Y-%m-%d %H:%M:%S"
COL_IDLE = 2          # B
COL_PCT_BASE = 3      # C = 10%, L = 100%


MONTHS = {"jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
          "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12}


def parse_director(path):
    """Return {'100%': (start,end), ...} + 'Active Idle' + 'Calibration N'.

    Handles both Java log locales:
      9月 22, 2025 9:40:26 下午   (zh)
      Sep 20, 2026 4:56:43 PM    (en)
    """
    ts_re = re.compile(
        r"^([A-Za-z0-9]+)\s+(\d{1,2}),\s*(\d{4})\s+(\d{1,2}):(\d{2}):(\d{2})"
        r"\s*(上午|下午|AM|PM)", re.IGNORECASE)
    msg_re = re.compile(r"interval \d+ : (.+?) run(?: in)? (progress|completed)")
    windows = {}
    for line in open(path, encoding="utf-8", errors="replace"):
        tm = ts_re.match(line)
        mm = msg_re.search(line)
        if not (tm and mm):
            continue
        mon_s, day, year, h, mi, s, half = tm.groups()
        if mon_s.isdigit():
            mon = int(mon_s)
        else:
            mon = MONTHS.get(mon_s.lower()[:3])
            if mon is None:
                continue
        pm = half in ("下午", "PM", "pm")
        h = int(h)
        if pm and h < 12:
            h += 12
        if not pm and h == 12:
            h = 0
        ts = datetime.datetime(int(year), mon, int(day), h, int(mi), int(s))
        name, kind = mm.groups()
        if kind == "progress":
            windows[name] = [ts, None]
        else:
            if name in windows:
                windows[name][1] = ts
    return {k: tuple(v) for k, v in windows.items() if v[1] is not None}


def load_csv(path):
    rows = []
    with open(path, newline="") as f:
        for r in csv.DictReader(f):
            try:
                ts = datetime.datetime.strptime(r["timestamp"], TS_FMT)
            except (ValueError, KeyError):
                continue
            rows.append((ts, r))
    return rows


def load_ptd(path):
    """Parse PTD -l log lines:
    MM-DD-YYYY HH:MM:SS.mmm,Watts,v,Volts,v,Amps,v,PF,v,Mark,name
    Returns [(ts, {'wt_p_w': v}), ...]"""
    rows = []
    pat = re.compile(
        r"^(?:Time,)?(\d{2})-(\d{2})-(\d{4}) (\d{2}):(\d{2}):(\d{2})\.\d+,"
        r"Watts,([-\d.eE+]+)")
    for line in open(path, errors="replace"):
        m = pat.match(line)
        if m:
            mon, day, year, h, mi, s, w = m.groups()
            rows.append((datetime.datetime(int(year), int(mon), int(day),
                                           int(h), int(mi), int(s)),
                         {"wt_p_w": w}))
    return rows


def fmax(rows, col, win):
    """Max of numeric col within window; None if no data."""
    vals = []
    for ts, r in rows:
        if win[0] <= ts <= win[1]:
            try:
                vals.append(float(r[col]))
            except (ValueError, KeyError, TypeError):
                pass
    return max(vals) if vals else None


def fmax_sum(rows, cols, win):
    """Max of row-wise sum of cols within window; None if no data."""
    vals = []
    for ts, r in rows:
        if win[0] <= ts <= win[1]:
            try:
                vals.append(sum(float(r[c]) for c in cols))
            except (ValueError, KeyError, TypeError):
                pass
    return max(vals) if vals else None


def clip_window(win, sample_secs):
    """Sampling window: last sample_secs of the level window."""
    start, end = win
    span = (end - start).total_seconds()
    if span < sample_secs:
        cut = start + datetime.timedelta(seconds=span * 0.5)
        return cut, end, span
    return end - datetime.timedelta(seconds=sample_secs), end, span


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--template", required=True)
    ap.add_argument("--director", required=True)
    ap.add_argument("--bmc", required=True)
    ap.add_argument("--nvme")
    ap.add_argument("--laptop", required=True)
    ap.add_argument("--ptd", help="PTD -l power log (WT310E via CCS; preferred meter source)")
    ap.add_argument("--out")
    ap.add_argument("--sample-secs", type=int, default=600)
    ap.add_argument("--rating", type=float, default=1300.0)
    args = ap.parse_args()

    windows = parse_director(args.director)
    if not windows:
        sys.exit("no intervals parsed from director log")
    levels = [k for k in windows if re.fullmatch(r"\d+%", k)]
    print("intervals:", ", ".join(sorted(windows, key=lambda k: windows[k][0])))
    if not levels:
        sys.exit("no load-level intervals found")

    bmc = load_csv(args.bmc)
    laptop = load_csv(args.laptop)
    # sanitize X232 outer probe: rare glitches to ~100C (inner stays ~32C);
    # inlet air >60C is physically impossible here (BMC inlet reads ~38C)
    laptop_sane = []
    for ts, r in laptop:
        v = r.get("temp_outer_c")
        try:
            ok = v not in (None, "", "NA") and float(v) <= 60.0
        except ValueError:
            ok = False
        r2 = dict(r)
        r2["temp_outer_c"] = v if ok else "NA"
        laptop_sane.append((ts, r2))
    laptop = laptop_sane
    ptd = load_ptd(args.ptd) if args.ptd else []
    if ptd:
        print("meter source: PTD log (%d readings, %s .. %s)"
              % (len(ptd), ptd[0][0], ptd[-1][0]))
    else:
        print("meter source: laptop csv wt_p_w")
    nvme = load_csv(args.nvme) if args.nvme else []
    nv_cols = ([c for c in nvme[0][1] if c.startswith("nvme")]
               if nvme else [])
    if not nvme:
        print("WARN: no nvme csv given, HDD/SSD Temp -> /")

    out = args.out or os.path.splitext(args.template)[0] + "_filled.xlsx"
    shutil.copyfile(args.template, out)
    wb = load_workbook(out)
    ws = wb["Sheet1"]

    meter_max_overall = None
    print("\n%-10s %-11s %-8s %-9s %-9s %-9s %-9s" %
          ("level", "window-end", "WT310E W", "BMCin W", "CPU0C", "inletC", "rpm1"))

    def put(row, col, val, nd=1):
        if val is None:
            ws.cell(row=row, column=col).value = "/"
        else:
            ws.cell(row=row, column=col).value = round(val, nd)

    def handle(name, col):
        nonlocal meter_max_overall
        cw = clip_window(windows[name], args.sample_secs)
        win, span = cw[:2], cw[2]
        if span < args.sample_secs:
            print("WARN: %s interval %.0fs < %ds sample window, using last half"
                  % (name, span, args.sample_secs))
        inlet = fmax(laptop, "temp_outer_c", win)
        if inlet is None:
            inlet = fmax(bmc, "fb_inlet_c", win)
        c0 = fmax(bmc, "cpu0_c", win)
        c1 = fmax(bmc, "cpu1_c", win)
        put(4, col, inlet)
        put(5, col, c0)
        put(6, col, c1)
        put(7, col, None if (c0 is None and c1 is None) else
            max(x for x in (c0, c1) if x is not None))
        put(8, col, fmax(bmc, "mem_pwr", win))
        if nvme:
            temps = [fmax(nvme, c, win) for c in nv_cols]
            temps = [t for t in temps if t is not None]
            if not temps:
                # sparse series may miss a short sample window entirely
                # (e.g. 65 s cadence vs short rehearsal levels); fall back
                # to the full level window - drive temps move slowly
                full = windows[name]
                temps = [fmax(nvme, c, full) for c in nv_cols]
                temps = [t for t in temps if t is not None]
            put(9, col, max(temps) if temps else None)
        else:
            ws.cell(row=9, column=col).value = "/"
        for i, r in enumerate(range(12, 18)):
            v = fmax(bmc, "fan%d_rpm" % (i + 1), win)
            ws.cell(row=r, column=col).value = None if v is None else int(v)
        put(18, col, fmax_sum(bmc, ["psu1_pout", "psu2_pout"], win))
        put(19, col, fmax_sum(bmc, ["psu1_pin", "psu2_pin"], win))
        meter = None
        if ptd:
            meter = fmax(ptd, "wt_p_w", win)
        if meter is None:
            meter = fmax(laptop, "wt_p_w", win)
        put(20, col, meter)
        if meter is not None:
            meter_max_overall = meter if meter_max_overall is None \
                else max(meter_max_overall, meter)
        bmcin = fmax_sum(bmc, ["psu1_pin", "psu2_pin"], win)
        print("%-10s %-11s %-8s %-9s %-9s %-9s %-9s" %
              (name, win[1].strftime("%H:%M:%S"),
               "-" if meter is None else "%.1f" % meter,
               "-" if bmcin is None else "%.1f" % bmcin,
               "-" if c0 is None else "%.1f" % c0,
               "-" if inlet is None else "%.1f" % inlet,
               "-" if fmax(bmc, "fan1_rpm", win) is None
               else "%d" % fmax(bmc, "fan1_rpm", win)))

    for pct in sorted(levels, key=lambda k: int(k.rstrip("%"))):
        handle(pct, COL_PCT_BASE + int(pct.rstrip("%")) // 10 - 1)
    if "Active Idle" in windows:
        handle("Active Idle", COL_IDLE)
    for r in (10, 11):                       # NIC / GPU: not applicable
        for c in range(COL_IDLE, 13):
            ws.cell(row=r, column=c).value = "/"

    ws.cell(row=22, column=2).value = int(args.rating)
    if meter_max_overall is None:
        ws.cell(row=23, column=2).value = "NA"
        ws.cell(row=24, column=2).value = "PENDING"
        verdict = "no WT310E data in any window"
    else:
        ok = meter_max_overall <= args.rating
        ws.cell(row=23, column=2).value = "是" if ok else "否"
        ws.cell(row=24, column=2).value = "PASS" if ok else "FAIL"
        verdict = ("max meter power %.1f W vs %.0f W -> %s"
                   % (meter_max_overall, args.rating,
                      "PASS" if ok else "FAIL"))
    wb.save(out)
    print("\n" + verdict)
    print("saved:", out)


if __name__ == "__main__":
    main()
