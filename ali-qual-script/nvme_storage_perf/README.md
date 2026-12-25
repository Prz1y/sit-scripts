# nvme_storage_perf — Ali SSD Basic Performance Qualification Suite

English | [简体中文](README.zh-CN.md)

Version 3.1 (2026-09-29). End-to-end automation of the Ali test case
"SSD basic performance under the OS under test" for NVMe direct-attach
servers.

## What it does

```
Phase 0  preflight    deps (installs openpyxl/sysstat from the distro
                      remote source if missing), auto-detects target
                      NVMe disks by model, evidence: fio version,
                      NUMA nodes, dmidecode, PCIe link states, per-disk
                      firmware, device inventory, disk->BDF->NUMA map,
                      power-management state (evidence only), spec values
Phase 1  pre-check    SMART std-1 per disk -> OS log full clear
                      (dmesg + messages/secure + journald vacuum +
                      restart rsyslog/journald) -> SEL save + clear
Phase 2  multi-disk   per scenario in test-case order SR -> RR -> SW -> RW:
                        steady-state wipe, all disks simultaneously
                          SR/SW: 1M seq write, loops=2 x 3 rounds = 6 passes
                          RR/RW: 4K randwrite, numjobs=4/disk, QD64, 8 h
                        spec round (datasheet conditions, feeds sheet1/2/3;
                        replaces the old jobs=1 round — no extra rounds):
                          SR/SW: 128K seq, numjobs=1,  QD=256
                          RR/RW: 4K rand,  numjobs=32, QD=128
                        latency round RR/RW only (feeds the sheet1/2
                        random-latency cells): 4K rand, numjobs=1, QD=1
                        (Q1T1, matches the datasheet QD1 latency tier;
                        the IOPS spec round above is not affected)
                        use-case round jobs=4, QD64, 10 min (unchanged;
                        feeds the consistency sheets)
                        one fio job section per disk -> per-disk bw/iops/lat
                        iostat per-disk series: 1 s formal/spec, 10 s wipes
                        temperature: ipmitool elist + per-disk nvme
                      smart-log temperature, every 30/60 s
Phase 3  single-disk  first detected disk, same per-scenario structure
Phase 4  post-check   SMART std-2, OS/SEL log collect
Phase 5  report       perf_report.py parse -> csv/, build -> report/*.xlsx
                      (workbook replicates the customer 8-sheet template
                      from scratch, plus a provenance sheet)
```

Wall time (12-disk P7A40, mode=all): about 40 h. Without the
preconditioning wipes (`SKIP_WIPES=yes`): about 2.5 h.

## Files

| File | Purpose |
|---|---|
| `nvme_storage_perf.sh` | orchestrator: phases, fio engine, samplers, checkpoints |
| `perf_report.py`      | `parse` (stdlib only) -> csv/; `build` (openpyxl) -> xlsx |
| `deploy_194.sh`       | example driver: upload + remote syntax check + tmux launch |

## Requirements

- RHEL7/8/9-like guest, root, kernel nvme driver bound
- fio (3.13 per test case — other versions warn + record, do not block),
  nvme-cli, smartmontools, pciutils, sysstat, python3; ipmitool recommended
- openpyxl auto-installed in preflight; if the source lacks it, parse/CSV
  still succeed and `build` can run anywhere openpyxl exists

## Usage

Run on the server as root:

```bash
bash nvme_storage_perf.sh -m all          # multi + single, one session
bash nvme_storage_perf.sh -m all -b /path/NVME_ALI_QUAL_<ts>   # resume
bash nvme_storage_perf.sh -m report -b /path/NVME_ALI_QUAL_<ts>  # rebuild report
SKIP_WIPES=yes bash nvme_storage_perf.sh -m all           # formal runs only
```

Every step writes `<BASE_DIR>/state/<step>.done`; a rerun with `-b`
skips completed steps. A later `-m single -b <multi-run-dir>` folds the
single-disk suite into the same report.

The `deploy_194.sh` driver (now LF-only) is an example of the upload pipeline:
strip CRLF -> upload via stdin -> remote `bash -n` / `py_compile` ->
tmux launch (accepts optional positional `[mode]`, default `all`). Host and
password come from the environment (`SSH_HOST`, `SSHPASS`), never from the file.
Note: `mkdir -p $REMOTE_DIR` currently appears on line 30 after line 23 writes
to `$REMOTE_DIR/$f`, so ensure `/root/ali_qual` exists beforehand.

### Environment overrides

| Variable | Default | Meaning |
|---|---|---|
| `MODE` | `all` | same as `-m` |
| `TARGET_DEVS` | auto | space-separated block dev names |
| `SINGLE_DEV` | first disk | block dev used by the single-disk suite |
| `DEV_MODEL_FILTER` | `P7A40` | lsblk MODEL filter for auto-detection |
| `RUNTIME` | `600` | formal run seconds |
| `WIPE_SEQ_RUNTIME` | unset | set => time-based seq wipe (flow tests) |
| `WIPE_SEQ_ROUNDS` / `WIPE_SEQ_LOOPS` | `3` / `2` | seq wipe passes |
| `WIPE_RAND_RUNTIME` | `28800` | 4K rand wipe seconds |
| `SETTLE_SECS` | `10` | pause between runs |
| `FIO_BIN` | `fio` | fio executable; use an absolute path to pin the required version |
| `NUMA_BIND` | `local` | binds each disk to its NUMA node; set `no` to disable or `balanced` to partition node CPUs evenly among disks |
| `TEMP_INTERVAL_FORMAL` / `TEMP_INTERVAL_WIPE` | `30` / `60` | temp sampling seconds |
| `SPEC_COND` | `yes` | `no` = legacy jobs=1/4 round pair instead of spec+jobs4 |
| `SPEC_SEQ_BS` / `SPEC_SEQ_JOBS` / `SPEC_SEQ_QD` | `128k` / `1` / `256` | sequential spec round |
| `SPEC_RAND_BS` / `SPEC_RAND_JOBS` / `SPEC_RAND_QD` | `4k` / `32` / `128` | random spec round |
| `SPEC_RUNTIME` | = `RUNTIME` | spec round seconds |
| `SPEC_LAT_Q1T1` | `yes` | dedicated 4K jobs=1/QD=1 round feeds the sheet1/2 random-latency cells; `no` = report spec-round latency instead |
| `LAT_RUNTIME` | = `SPEC_RUNTIME` | Q1T1 latency round seconds |
| `SPEC_SR_MBPS` / `SPEC_SW_MBPS` / `SPEC_RR_KIOPS` / `SPEC_RW_KIOPS` | `14200` / `9500` / `3300` / `570` | datasheet spec values written to `inventory/spec_values.txt` and the report |
| `SPEC_LAT_*_US` | `7/6/49/6` | QD1 latency spec, informational only |

## Output layout

```
NVME_ALI_QUAL_<ts>/
  run.log                 whole-run log
  state/                  checkpoint markers
  inventory/              host/cpu/pcie/nvme list, dev_inventory.csv,
                          numa_map.txt (disk->BDF->NUMA), fio version
  smart_logs/             pre/post standard SMART logs
  sel_logs/               pre_clear.elist, post.elist
  logs/                   OS clear marker, post dmesg/journal/messages
  perf_data/              *.fio job files + fio JSON per run/wipe
  monitor/                <tag>_iostat.log
  temp/                   <tag>_elist.log, <tag>_nvme_temp.log
  csv/                    formal_results, spec_results, lat_results,
                          spec_check, consistency_<scen>, crosscheck,
                          uniformity, temp_*  (regenerable)
  report/                 SSD性能测试结果_<ts>.xlsx
```

## Report / judgment rules

- Sheets replicate the customer template: single-disk table, multi-disk
  per-slot table, per-slot averages, four consistency sheets, temperature
  sheet, plus a provenance sheet documenting every data source.
- Single/multi sheets are fed by the datasheet-condition spec rounds:
  per disk/row-pair, first row = sequential condition (128K jobs=1 QD=256,
  bandwidth + latency), second row = random condition (4K jobs=32 QD=128,
  IOPS + latency). Random-scenario latency cells (R/S) are measured by the
  dedicated Q1T1 round (4K jobs=1/QD=1) so they compare against the QD1
  latency spec tier. SPEC columns are pre-filled from the PBlaze7 7A40
  3.84TB datasheet (14200 / 9500 MB/s, 3300 / 570 KIOPS; latency spec is
  the QD1 value, informational only). PASS = ratio >= 85%, live formulas.
- The multi-disk sheet is a concurrent run of all disks; host CPU/PCIe may
  bottleneck per-disk spec attainment there — the single-disk sheet is the
  spec-attainment basis. `csv/spec_check.csv` re-judges every disk
  automatically.
- Consistency: iostat 1 s series of the jobs=4 run, drop first 110 s and
  last 50 s (615 samples -> 455 points), in-band = mean 95%..105%.
  Thresholds 4KRR >= 80%, 4KRW >= 70%, 1M SR/SW >= 90%; separate check
  for any point < 50% of mean. Short runs that cannot be trimmed report
  `N/A(未裁剪)`. iostat's first report (since-boot average) is always
  dropped.
- `csv/crosscheck.csv`: fio per-disk sum vs iostat window mean (formal and
  spec rounds), flagged when deviation > 5%. `csv/uniformity.csv`: slot
  95-105% uniformity.

## Report formatting specification

- Consistency sheet layout: r1 data-source note, r2 scenario title,
  r3 disk headers, r4+ data points, stat rows directly after the data;
  charts anchor to the RIGHT of each table.
- Measured numbers (bandwidth, IOPS(K), latency, ratios, averages,
  consistency points / mean / 95% / 105%) use 2-decimal accounting
  format `0.00_);[Red]\(0.00\)`; ratios display as `0.85`.
- In-band ratio row keeps percent format `0.0%`. Temperature sheet:
  per-disk `0`, all-disk average `0.0`.
- Consistency charts 13 x 25 cells, temperature chart 13 x 30 cells.

## Notes

- Never reboot or power-cycle during a run.
- fio JSON pitfalls (handled in code, do not re-guess): `bw` is KiB/s in
  all versions (B/s lives in `bw_bytes`), 2.x `lat` is us — parse by
  field name, not by version.
- fio 3.13 on Alibaba Cloud Linux 3 / glibc >= 2.30 needs a gettid guard
  and gcc10 needs -fcommon to build.

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_storage_perf.sh](nvme_storage_perf.sh) | Runs the single/multi-device FIO and NUMA test modes. | Set the test drives and FIO settings, then use the documented `-m single`, `-m multi`, `-m all` or `-m report` modes. Report mode uses `-b <result-dir>`. |
| [perf_report.py](perf_report.py) | Parses the captured FIO data and renders XLSX reports. | Use the `parse` and `build` subcommands described above or the main runner's report mode. Install openpyxl for XLSX output. |
| [deploy_194.sh](deploy_194.sh) | Deployment wrapper for the recorded Alibaba test host. | Review its host and destination variables before invoking it on an authorized controller. Run the benchmark independently from the SUT afterward. |
