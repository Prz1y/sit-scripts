# Recordstoreperf case orchestration

Keeps disk binding, case selection, full/quick workloads, and result packaging together. Provide the matching `recordstoreperf` executable and dynamic libraries in the paths checked by the suite. Set the drive and BDF list in `config/disk.conf`.

## How to use

Run from this directory (`recordstoreperf_tools/`). Use `env_check.sh` and `run_orchestrate.sh --dry-run` before running destructive workloads. Full and quick workloads live in separate registered case trees (`test_script/` and `test_script_quick/`).

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [env_check.sh](env_check.sh) | Read-only preflight for tools, `recordstoreperf` binary/libs, drivers, HugePages, NVMe inventory, and capacity. | `sudo bash env_check.sh [<bdf>] [--confirm-capacity] [--install-deps] [--init-hugepages] [--clean-stale-hugepages]`. `--install-deps` supports `yum`/`dnf`/`apt`/`zypper`. |
| [run_orchestrate.sh](run_orchestrate.sh) | Reads `config/disk.conf` and orders serial (stage 1) then round-robin parallel (stage 2) execution. | `bash run_orchestrate.sh [--conf config/disk.conf] [--dry-run] [--quick] [--resume] [--stop]`. |
| [run_tests.sh](run_tests.sh) | Runs registered workloads for one target BDF. | `sudo bash run_tests.sh <deviceId> [case ...]` (flags: `--list`, `--quick`, `--dry-run`, `--resume`, `--rerun-failed`, `--suite`). |
| [run_parallel_tests.sh](run_parallel_tests.sh) | Starts tests across multiple assigned devices (each with isolated `workdir` and results under `results/<device>/`). | `sudo bash run_parallel_tests.sh [--split] <device1> <device2> [device3 ...]`. Use `tmux` or `nohup`. |
| [run_quick_tests.sh](run_quick_tests.sh) | Thin wrapper calling `run_tests.sh --quick` (1 parameter combination per case, `runtime=10s`). | `sudo bash run_quick_tests.sh <deviceId> [case ...]` (`--list`, `--dry-run`, `--rerun-failed`). |
| [disk_bind_one_disk.sh](disk_bind_one_disk.sh) | Rebinds one PCIe device to the chosen kernel/userspace driver. | `sudo bash disk_bind_one_disk.sh <driver_name> <bdf>`. |
| [disk_switch.sh](disk_switch.sh) | Checks state via `env_check.sh` and switches between `uio_pci_generic` and `nvme` (reusing `disk_bind_one_disk.sh`). | `sudo bash disk_switch.sh {to-kernel|to-user} <bdf> [--no-check] [--dry-run] [-y|--yes]`. |
| [pack_results.sh](pack_results.sh) | Archives `results/` while deleting/excluding `*/workdir/recordstoreperf` binary copies (retaining `recordstoreperf.LOG*`). | `bash pack_results.sh [--dry-run] [scope] [output.tgz]`. Default output: `recordstoreperf_test_results_all_<ts>.tgz`. |
| [clean_results.sh](clean_results.sh) | Cleans generated artifacts under `results/`. | `bash clean_results.sh [deviceId] [--dry-run] [-y] [--keep N]`. |
| [utils.sh](utils.sh) | Shared case, environment, and drive utility functions. | Sourced by workload and orchestration scripts. |

## Subdirectories

- [Recordstoreperf run configuration](config/README.md)
- [Recordstoreperf workload library](lib/README.md)
- [Recordstoreperf NUMA checks](numa/README.md)
- [Full recordstoreperf case definitions](test_script/README.md)
- [Quick recordstoreperf case definitions](test_script_quick/README.md)
- [Recordstoreperf case utilities](tools/README.md)
