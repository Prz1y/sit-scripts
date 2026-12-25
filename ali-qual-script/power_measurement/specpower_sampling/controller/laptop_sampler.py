#!/usr/bin/env python3
"""Laptop-side instrument sampler for the PSU max-power test.

COM6  Yokogawa WT310E power analyzer (RS232 via Prolific, 9600 8N1).
      Numeric item list mapped at startup via :NUMERIC:NORMAL?
      (e.g. ITEM1 U, ITEM2 I, ITEM3 P, ITEM4 LAMB), then each cycle polls
      :NUMERIC:NORMAL:VALUE? <idx> for each item.
COM8  PCsensor TEMPerX232 temp/humidity sensor (CH341, 9600 8N1):
      'ReadTemp' -> Temp-Outer / Temp-Inner / %RH.

Output: logs/laptop_*.csv, one line per cycle (default 3 s):
  timestamp,wt_u_v,wt_i_a,wt_p_w,wt_pf,temp_outer_c,temp_inner_c,rh_pct

Usage: python laptop_sampler.py [--once] [--interval 3]
"""
import argparse
import csv
import datetime
import os
import re
import time

import serial

WT_PORT = "COM6"
X232_PORT = "COM8"
LOGDIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "logs")


def ask(s, cmd, ends, timeout):
    """Write cmd, read until one of `ends` appears or timeout."""
    s.reset_input_buffer()
    s.write(cmd)
    buf = b""
    deadline = time.time() + timeout
    while time.time() < deadline:
        chunk = s.read(64)
        if chunk:
            buf += chunk
            if any(e in buf for e in ends):
                break
    return buf.decode("ascii", "replace")


class WT310E:
    def __init__(self, port):
        self.s = serial.Serial(port, 9600, timeout=0.2, write_timeout=1.0)
        resp = ask(self.s, b":NUMERIC:NORMAL? \r\n", [b"\r\n"], 3.0)
        items = re.findall(r"ITEM(\d+)\s+([A-Z]+)", resp)
        if items:
            # long form: ":NUM:NUM 4;ITEM1 U,1;ITEM2 I,1;..."
            self.m = {v: int(k) for k, v in items}
        else:
            # short form (headers off, e.g. after a PTD session):
            # "5;U,1;I,1;P,1;LAMB,1;FU,1"
            body = resp.split(";", 1)[1] if ";" in resp else ""
            names = [p.split(",")[0].strip() for p in body.split(";") if p.strip()]
            self.m = {name: i + 1 for i, name in enumerate(names)}
        if "P" not in self.m:
            raise RuntimeError("WT310E numeric list has no P item: %r" % resp)

    def read(self):
        out = {}
        for name, idx in self.m.items():
            resp = ask(self.s, (":NUMERIC:NORMAL:VALUE? %d\r\n" % idx).encode(),
                       [b"\r\n"], 2.0).strip()
            try:
                out[name] = float(resp)
            except ValueError:
                out[name] = None
        return out


class X232:
    def __init__(self, port):
        self.s = serial.Serial(port, 9600, timeout=0.2, write_timeout=1.0)

    def read(self):
        buf = ask(self.s, b"ReadTemp\r\n", [b"\x00"], 3.0)

        def f(pat):
            m = re.search(pat, buf)
            return float(m.group(1)) if m else None

        return (f(r"Temp-Outer:\s*(-?[\d.]+)"),
                f(r"Temp-Inner:\s*(-?[\d.]+)"),
                f(r"\],\s*([\d.]+)\s*\[%RH\]"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--once", action="store_true", help="single cycle then exit")
    ap.add_argument("--interval", type=float, default=3.0)
    args = ap.parse_args()

    os.makedirs(LOGDIR, exist_ok=True)
    wt = x2 = None
    try:
        wt = WT310E(WT_PORT)
        print("WT310E items:", wt.m)
    except Exception as e:
        print("WARN: WT310E on %s unavailable (%s)" % (WT_PORT, e))
        print("      (expected when PTD owns COM6; power then comes from PTD log)")
    try:
        x2 = X232(X232_PORT)
        print("TEMPerX232 ok")
    except Exception as e:
        raise SystemExit("TEMPerX232 init failed: %s" % e)

    out = os.path.join(LOGDIR, "laptop_%s.csv" %
                       datetime.datetime.now().strftime("%Y%m%d_%H%M%S"))
    f = open(out, "w", newline="")
    w = csv.writer(f)
    w.writerow(["timestamp", "wt_u_v", "wt_i_a", "wt_p_w", "wt_pf",
                "temp_outer_c", "temp_inner_c", "rh_pct"])
    print("laptop sampler ->", out, flush=True)
    try:
        while True:
            t0 = time.time()
            ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            wv = {}
            if wt is not None:
                try:
                    wv = wt.read()
                except Exception as e:
                    print("WT310E read error:", e)
            try:
                outer, inner, rh = x2.read()
            except Exception as e:
                print("X232 read error:", e)
                outer = inner = rh = None
            row = [ts, wv.get("U"), wv.get("I"), wv.get("P"), wv.get("LAMB"),
                   outer, inner, rh]
            w.writerow(row)
            f.flush()
            print(",".join("" if v is None else str(v) for v in row), flush=True)
            if args.once:
                break
            dt = time.time() - t0
            if dt < args.interval:
                time.sleep(args.interval - dt)
    finally:
        f.close()


if __name__ == "__main__":
    main()
