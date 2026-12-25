# Tianyi Cloud DDR5 qualification

Run inventory/recognition first, then the case-specific pressure or performance path. Prepare STREAM, the required `lmbench` tools and the Intel MLC executable before performance. Use the Redfish inventory helper from a machine with BMC access.

## Distro and log-path support

- `check_and_build.sh`, `memory_perf_test.sh`, and `setup_perf_env.sh` use `yum` / `dnf` / `apt-get` fallback to install `libtirpc` (`libtirpc-dev` on Debian/Ubuntu; `memory_perf_test.sh` also emits a distro-aware install hint including `libgomp1 libtirpc-dev` on Debian/Ubuntu).
- `mem_stress_test.sh`, `memory_pressure_test.sh`, and `memory_system_identify_test.sh` check `/var/log/messages`, then `/var/log/syslog`, then `journalctl -b --no-pager` when collecting system logs.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [memory_system_identify_test.sh](memory_system_identify_test.sh) | Runs the DIMM/system recognition case (`dmidecode`, `free`, `meminfo`, `dmesg`, messages/syslog/journalctl, optional `mcelog`/`ipmitool`). | Run on the assigned SUT; saves evidence to `system_identify_logs/`. |
| [get_sys_info.sh](get_sys_info.sh) | Collects host kernel cmdline, CPU governor/frequency, and DIMM information. | Run on the SUT and keep its inventory with the case evidence. |
| [redfish_memory_info.py](redfish_memory_info.py) | Reads BMC-side memory inventory using Redfish (`requests`, `verify=False`). | `python3 redfish_memory_info.py --host <bmc-ip> --user <user> --password <pass> [--timeout 30] [--output-dir <dir>]`. Short flags: `-H`, `-u`, `-p`, `-t`, `-o`. Default output: `./redfish_logs/<YYYYMMDD_HHMMSS>/` (raw JSON, parsed JSON, CSV, summary TXT). |
| [setup_perf_env.sh](setup_perf_env.sh) | Prepares STREAM (`/tmp/stream_test`), `lmbench` (`/tmp/lmbench_test`, downloaded from SourceForge), and checks MLC (`/tmp/mlc_test`). | Review download and build paths, then run on the SUT with `gcc`, `make`, and `wget` (`yum`/`dnf`/`apt-get` fallback for `libtirpc`). |
| [build_lmbench.sh](build_lmbench.sh) | Extracts, patches, and builds `/tmp/lmbench_test/lmbench-3.0-a4.tgz`. | Use on the SUT after the source tarball is placed in `/tmp/lmbench_test`. |
| [check_and_build.sh](check_and_build.sh) | Checks and builds STREAM and `lmbench` binaries under `/tmp/{stream,lmbench}_test` (`yum`/`dnf`/`apt-get` fallback for `libtirpc`). | Run before the performance case on an assigned test host with the matching sources. |
| [persist_tools.sh](persist_tools.sh) | Copies `/tmp/memory_perf_test.sh` and `/tmp/{stream,mlc,lmbench}_test` into `/root/memory_perf_test/tools/`. | Review source and destination settings before running on the SUT. |
| [memory_perf_test.sh](memory_perf_test.sh) | Runs the STREAM/MLC/`lmbench` performance matrix. | `bash memory_perf_test.sh {--dryrun\|--run\|--help}` (`-d` default, `-r`). Outputs to `memory_perf_result/`. |
| [mem_stress_test.sh](mem_stress_test.sh) | Runs the 48-hour `memtester` memory stress case and monitor (disables swap and clears `dmesg` / `/var/log/messages` or `/var/log/syslog`). | `bash mem_stress_test.sh {dryrun\|start\|stop\|status}`. Outputs to `mem_stress_dryrun_<ts>/` or `mem_stress_48H_<ts>/`. |
| [memory_pressure_test.sh](memory_pressure_test.sh) | Starts, checks and stops a 48-hour `memtester` + `nmon` pressure process (requires root, `memtester`, `nmon`, `bc`; clears `dmesg` and `/var/log/messages` or `/var/log/syslog`). | `bash memory_pressure_test.sh {start\|stop\|status}`. Outputs to `memory_pressure_logs/`. |

## Subdirectories

- [DDR5 STREAM build input](perf_tools/README.md)
