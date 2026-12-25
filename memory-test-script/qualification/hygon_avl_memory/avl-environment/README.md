# Hygon AVL runtime helpers

The scripts assume the original AVL tool distribution under `/root/hygon-avl-610407-004`, including `packages/*.deb`, `hygon-stream/`, and `SHA256SUMS`. This source checkout carries the reviewed helpers. Supply the matching runtime package before running the formal cases.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [prepare-tools.sh](prepare-tools.sh) | Validates `SHA256SUMS`, checks Ubuntu 22.04 `amd64` + kernel `5.15.0-25-generic`, extracts `packages/*.deb` into `tool-root/`, symlinks `bin/{lat_mem_rd,memtester,stressapptest,numactl}`, and checks `ldd`. | Run in the deployed toolkit directory with its `SHA256SUMS` and architecture-matched packages. |
| [env.sh](env.sh) | Sourced-only Bash helper (`# shellcheck shell=bash`) that prepends `<avl-kit>/bin` to `PATH`. | Sourced by `launch-avl-sat.sh` via `. ./env.sh`. |
| [run-avl-pressure.py](run-avl-pressure.py) | Supervises one AVL memory-pressure run (`smoke`=12s, `formal`=172800s / 48h) and writes `status.json`, `invocation.json`, and `dmesg` logs. | `python3 run-avl-pressure.py <stressapptest\|memtester> <smoke\|formal> <expected-serial> <result-dir>`. Checks kernel `5.15.0-25-generic`, 24 target DIMMs (`CXMR4E832R8AS-CB1C`), and active test processes. |
| [launch-avl-sat.sh](launch-avl-sat.sh) | Launches the formal `stressapptest` case in a fresh `tmux` session (`avl_sat_formal`). | `sudo bash launch-avl-sat.sh <expected-serial>`. Writes under `$KIT/pressure-results/<ts>_stressapptest_formal/`. |
| [check-avl-run.sh](check-avl-run.sh) | Read-only check of process counts, `status.json`, worker log freshness, and `dmesg_window.log` ECC candidates. | `bash check-avl-run.sh <result-dir>`. |
| [close-avl-run.sh](close-avl-run.sh) | Validates `status.json` close-out gates (currently `case == "memtester"` and `state == "DURATION_COMPLETE"`) and archives the run dir plus launcher log. | `bash close-avl-run.sh <result-dir> <launcher-log>`. |
| [stop-avl-run.sh](stop-avl-run.sh) | Sends `SIGTERM` to the active `run-avl-pressure.py` supervisor and reports shutdown status. | `bash stop-avl-run.sh <result-dir>`. |
| [run-avl-stream-capture.sh](run-avl-stream-capture.sh) | Captures placement, topology, DIMM info, and repeated `run-avl-stream` outputs on an idle host. | `bash run-avl-stream-capture.sh <output-dir> [repeats]` (default `repeats=5`). |
| [run-lmbench-capture.sh](run-lmbench-capture.sh) | Samples per-NUMA-node local DRAM latency using `numactl` + `lat_mem_rd` on an idle host. | `bash run-lmbench-capture.sh <output-dir> [sizes...]` (default sizes: `4m 8m 16m 32m 64m`). |

## Subdirectories

- [AVL launcher](bin/README.md)
