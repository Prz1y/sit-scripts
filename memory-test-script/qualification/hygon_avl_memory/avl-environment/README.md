# Hygon AVL runtime helpers

The scripts assume the original AVL tool distribution, including bins and its checksum manifest. This source checkout carries the reviewed helpers. Supply the matching runtime package before running the formal cases.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [prepare-tools.sh](prepare-tools.sh) | Verifies and prepares the deployed AVL runtime. | Run in the deployed toolkit directory with its SHA256SUMS and architecture-matched binaries. |
| [env.sh](env.sh) | Sets common toolkit paths and environment variables. | Sourced by the other AVL wrappers. |
| [run-avl-pressure.py](run-avl-pressure.py) | Supervises an AVL memory-pressure runner and writes per-run evidence. | See `python3 run-avl-pressure.py --help` for positional case, mode, expected server serial and result directory. |
| [launch-avl-sat.sh](launch-avl-sat.sh) | Launches the formal StressAppTest case in a fresh tmux session. | `sudo bash launch-avl-sat.sh <expected-server-serial>` with the approved workload and complete runtime. |
| [check-avl-run.sh](check-avl-run.sh) | Checks status, worker processes and log freshness without altering the run. | `bash check-avl-run.sh <result-dir>`. |
| [close-avl-run.sh](close-avl-run.sh) | Checks completion and packages run evidence. | `bash close-avl-run.sh <result-dir> <launcher-log>` after the run has finished. |
| [stop-avl-run.sh](stop-avl-run.sh) | Requests an orderly stop of the named pressure run. | `bash stop-avl-run.sh <result-dir>` for the approved run. |
| [run-avl-stream-capture.sh](run-avl-stream-capture.sh) | Captures STREAM, placement and topology evidence. | `bash run-avl-stream-capture.sh <output-dir> [repeats]` with the matching STREAM kit. |
| [run-lmbench-capture.sh](run-lmbench-capture.sh) | Samples local DRAM latency using lmbench lat_mem_rd. | `bash run-lmbench-capture.sh <output-dir> [sizes...]` on the assigned host. |

## Subdirectories

- [AVL launcher](bin/README.md)
