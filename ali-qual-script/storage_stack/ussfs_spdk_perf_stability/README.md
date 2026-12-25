# USSFS and SPDK device tests

Use the original IEI workload or the architecture-appropriate single/multi-drive wrapper. Supply the USSFS/SPDK-compatible FIO and binaries (including `scripts/setup.sh` inside the SPDK directory) and match targets to their PCI BDFs.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ali_ussfs_perf_01_IEI_v1.2.sh](ali_ussfs_perf_01_IEI_v1.2.sh) | Original IEI USSFS performance case (`TIME=900`, `ramp_time=180`). | `sudo bash ali_ussfs_perf_01_IEI_v1.2.sh <dev> <BDF> <SPDK-dir> <FIO-dir>`. Outputs under `./<dev>/<dev>_log`. |
| [aliResultParseTerse.py](aliResultParseTerse.py) | Frozen Alibaba Python 2 script (`#!/usr/bin/python`) summarizing FIO terse results. | `python2 aliResultParseTerse.py -h` for input, output, `rwm`, and `IOPS`/`BW` arguments. Kept read-only. |
| [arm_spdk_single_disk_performance_test_v1.sh](arm_spdk_single_disk_performance_test_v1.sh) | ARM SPDK single-device performance (`TIME=900`, `ramp_time=180`; validates `/dev/<dev>`). | `sudo bash arm_spdk_single_disk_performance_test_v1.sh <dev> <BDF> <SPDK-dir> <FIO-dir>`. |
| [arm_spdk_multi_disk_stability_test_v1.sh](arm_spdk_multi_disk_stability_test_v1.sh) | ARM SPDK multi-device stability (`BS=16k`, `JOBS=1`, `IODEPTH=16`, `RAMP_TIME=180`; durations `12h` / `12h` / `6d`). | `sudo bash arm_spdk_multi_disk_stability_test_v1.sh <SPDK-dir> <FIO-dir>`. Outputs under `spdk_stability_test_<ts>/`. |
| [spdk_single_disk_performance_test_v2.sh](spdk_single_disk_performance_test_v2.sh) | Standard V2 single-device performance (`TIME=900`, `ramp_time=180`). | `sudo bash spdk_single_disk_performance_test_v2.sh <dev> <BDF> <SPDK-dir> <FIO-dir>`. |
| [spdk_single_disk_performance_test_v2_1012.sh](spdk_single_disk_performance_test_v2_1012.sh) | 1012 single-device performance variant (`TIME=900`, `ramp_time=180`). | `sudo bash spdk_single_disk_performance_test_v2_1012.sh <dev> <BDF> <SPDK-dir> <FIO-dir>`. |
| [spdk_multi_disk_stability_test_v3.sh](spdk_multi_disk_stability_test_v3.sh) | V3 multi-drive stability (`BS=16k`, `JOBS=1`, `IODEPTH=16`, `RAMP_TIME=180`; durations `12h` / `12h` / `6d`). | `sudo bash spdk_multi_disk_stability_test_v3.sh <SPDK-dir> <FIO-dir>`. Outputs under `spdk_stability_test_<ts>/`. |
| [spdk_multi_disk_stability_test_1022_preheat.sh](spdk_multi_disk_stability_test_1022_preheat.sh) | 1022 stability variant with preheat stage (`BS=16k`, `JOBS=1`, `IODEPTH=16`, `RAMP_TIME=180`; durations `12h` / `12h` / `6d` / `6d`). | `sudo bash spdk_multi_disk_stability_test_1022_preheat.sh <SPDK-dir> <FIO-dir>`. |
| [spdk_single_disk_performance_output_v2.py](spdk_single_disk_performance_output_v2.py) | Extracts metrics from `*.log` and `*.txt` in the current directory (`.`) into 6 sheets (requires `pandas` + `openpyxl`). | `cd <log-dir> && python3 /path/to/spdk_single_disk_performance_output_v2.py`. Writes `Spdk_Single_Disk_Performance_Report.xlsx`. |
