# Intel MLC and STREAM

The V15 wrappers run a memory performance matrix using the external Intel MLC (`./mlc`) and `lmbench` (`./lat_mem_rd`) executables plus companion STREAM sources. The latency runner provides short and formal profiles. All three scripts use `#!/bin/bash`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Mem_perf_test_V15.sh](Mem_perf_test_V15.sh) | Runs the V15 STREAM/MLC/`lat_mem_rd` matrix, records machine info, and toggles NUMA via IPMI + reboot. | Place `./mlc` and `./lat_mem_rd` in this directory; requires `gcc`, `dmidecode`, `ipmitool`, `numactl`, `bc`, and root. Run `sudo bash Mem_perf_test_V15.sh`. Writes `<CPU>_<DIMM>_<N>DIMM_mem_perf/`. |
| [Mem_perf_test_V15_locale_fix.sh](Mem_perf_test_V15_locale_fix.sh) | Locale-safe (`LANG=C`) V15 variant using `awk` instead of `bc`. | Run from this directory with the same external binaries. **Known quirks**: checks for `stream_arm` instead of `stream_Intel`, expects `STREAM-master.zip` (does not check existing `STREAM-master/`), and writes `Mem_perf_test_V15.sh` into `/etc/rc.d/rc.local` on reboot. |
| [run_lat_mlc_tests.sh](run_lat_mlc_tests.sh) | Runs configurable `lat_mem_rd` and MLC latency/bandwidth sweeps and archives results. | Run `bash run_lat_mlc_tests.sh --help`. Options: `-l <label>`, `-C <cpu_id>` (default `0`), `-m <local_node>`, `-r <remote_node>`, `-M <quick|full>` / `--quick` / `--full` / `--mode=<mode>` (default `quick`: 20s loaded-latency sample; `full`: 120s), `-f` (force `make`), `-h`/`--help`. Requires `./mlc`, `./lat_mem_rd`, `awk`, `date`, `dmidecode`, `lscpu`, `make`, `numactl`, `tar`, `tee`. Outputs `latency_mlc_<slug>_<ts>/` (summary, curve, and matrix CSVs, `metadata.txt`, `raw/`) and `.tar.gz`. |

> **System-state warning**: Both V15 scripts clear page caches (`echo 3 > /proc/sys/vm/drop_caches`) before STREAM iterations, and `Numa_change()` modifies `/etc/rc.d/rc.local`, sends vendor `ipmitool raw 0x3e 0x5c ...` commands to toggle NUMA, and **reboots the host**. Only run in an authorized test window.

## Subdirectories

- [Upstream STREAM source](STREAM-master/README.md)

## References

- [Original package reference](readme.txt)
