#!/usr/bin/env python3
"""BMC + NVMe observation sampler for the PSU max-power test on SUT.

Every cycle (default 3 s) -> logs/bmc_*.csv:
  dcmi total input power, PSU1/2 in/out power, CPU/MEM/FAN power,
  FB inlet temp, CPU0/CPU1 temp, FAN1-6 rpm.
Every 10th cycle (~30 s) -> logs/nvme_temps_*.csv: per-drive composite temp.

Usage: python3 bmc_sampler.py          (continuous)
       ONCE=1 python3 bmc_sampler.py   (single cycle, smoke)
"""
import csv
import glob
import json
import os
import re
import subprocess
import time
from datetime import datetime

LOGDIR = "/home/SPECpower2008-1.10/test59/logs"

BMC_COLS = ["timestamp", "total_in_w", "psu1_pin", "psu1_pout", "psu2_pin",
            "psu2_pout", "cpu_pwr", "mem_pwr", "fan_pwr", "fb_inlet_c",
            "cpu0_c", "cpu1_c", "fan1_rpm", "fan2_rpm", "fan3_rpm",
            "fan4_rpm", "fan5_rpm", "fan6_rpm"]
MAP = [("psu1_pin", "PSU1_PIn"), ("psu1_pout", "PSU1_POut"),
       ("psu2_pin", "PSU2_PIn"), ("psu2_pout", "PSU2_POut"),
       ("cpu_pwr", "CPU_Power"), ("mem_pwr", "MEM_Power"),
       ("fan_pwr", "FAN_Power"), ("fb_inlet_c", "FB_Inlet_Temp"),
       ("cpu0_c", "CPU0_Temp"), ("cpu1_c", "CPU1_Temp"),
       ("fan1_rpm", "FAN1_Speed"), ("fan2_rpm", "FAN2_Speed"),
       ("fan3_rpm", "FAN3_Speed"), ("fan4_rpm", "FAN4_Speed"),
       ("fan5_rpm", "FAN5_Speed"), ("fan6_rpm", "FAN6_Speed")]


def run(cmd, timeout=20):
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       universal_newlines=True, timeout=timeout)
    return p.stdout or ""


def sensor_map():
    d = {}
    for line in run(["ipmitool", "sensor"]).splitlines():
        parts = [x.strip() for x in line.split("|")]
        if len(parts) >= 2 and parts[1] not in ("na", ""):
            d[parts[0]] = parts[1]
    return d


def dcmi_total():
    m = re.search(r"Instantaneous power reading:\s+([\d.]+)",
                  run(["ipmitool", "dcmi", "power", "reading"]))
    return m.group(1) if m else "NA"


def nvme_row():
    row = {}
    devs = sorted(glob.glob("/dev/nvme*n1"),
                  key=lambda s: int(re.search(r"nvme(\d+)n1", s).group(1)))
    for dev in devs:
        idx = re.search(r"nvme(\d+)n1", dev).group(1)
        try:
            j = json.loads(run(["nvme", "smart-log", "-o", "json", dev],
                               timeout=15))
            # some nvme-cli versions wrap in "data", some are flat
            data = j.get("data", j)
            t = data.get("temperature", data.get("composite_temp"))
            if t is None:
                val = "NA"
            else:
                t = float(t)
                if t > 128:
                    t -= 273.15
                val = round(t, 1)
            row["nvme%s_c" % idx] = val
        except Exception:
            row["nvme%s_c" % idx] = "NA"
    return row


def main():
    os.makedirs(LOGDIR, exist_ok=True)
    once = os.environ.get("ONCE") == "1"
    ts = datetime.now().strftime("%Y%m%d_%H%M%S")
    bf = open(os.path.join(LOGDIR, "bmc_%s.csv" % ts), "w", newline="")
    bw = csv.writer(bf)
    bw.writerow(BMC_COLS)
    nf = open(os.path.join(LOGDIR, "nvme_temps_%s.csv" % ts), "w", newline="")
    nw = csv.writer(nf)
    nvme_header_done = False
    cycle = 0
    print("bmc sampler ->", bf.name, flush=True)
    try:
        while True:
            sm = sensor_map()
            row = [datetime.now().strftime("%Y-%m-%d %H:%M:%S"), dcmi_total()]
            row += [sm.get(k, "NA") for _, k in MAP]
            bw.writerow(row)
            bf.flush()
            print(",".join(map(str, row)), flush=True)
            cycle += 1
            if cycle % 10 == 1:
                nr = nvme_row()
                if not nvme_header_done:
                    nw.writerow(["timestamp"] + list(nr.keys()))
                    nvme_header_done = True
                nrow = [datetime.now().strftime("%Y-%m-%d %H:%M:%S")] + list(nr.values())
                nw.writerow(nrow)
                nf.flush()
                print("nvme: " + ",".join(map(str, nrow)), flush=True)
            if once:
                break
            time.sleep(3)
    finally:
        bf.close()
        nf.close()


if __name__ == "__main__":
    main()
