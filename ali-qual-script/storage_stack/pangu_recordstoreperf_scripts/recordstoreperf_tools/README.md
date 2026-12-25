# Recordstoreperf case orchestration

Keeps disk binding, case selection, full/quick workloads and result packaging together. Provide the matching recordstoreperf executable and dependencies in the paths checked by the suite. Set the drive and BDF list in config/disk.conf.

## How to use

Use the environment check and the orchestration preview for target selection. Full and quick workloads are separate registered case trees. Consider the written address range and driver binding for the selected test.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [env_check.sh](env_check.sh) | Inspects device, resource, hugepage and driver state. | Review `bash env_check.sh --help`, then run the matching read-only environment check. |
| [run_orchestrate.sh](run_orchestrate.sh) | Reads the disk config and orders serial or parallel test execution. | `bash run_orchestrate.sh --conf config/disk.conf --dry-run` shows the plan. `--quick` selects short cases and `--resume` uses prior completion records. |
| [run_tests.sh](run_tests.sh) | Runs registered workloads for one target. | `sudo bash run_tests.sh <device> [case ...]`. Check `--help` for the case selector and full or quick mode. |
| [run_parallel_tests.sh](run_parallel_tests.sh) | Starts tests across multiple assigned devices. | `sudo bash run_parallel_tests.sh [--split] <device1> <device2> [device3 ...]`. |
| [run_quick_tests.sh](run_quick_tests.sh) | Runs one short combination per selected case. | `sudo bash run_quick_tests.sh <device> [case ...]`. Uses the quick case definitions. |
| [disk_bind_one_disk.sh](disk_bind_one_disk.sh) | Rebinds one PCIe device to the chosen kernel/userspace driver. | `sudo bash disk_bind_one_disk.sh <nvme-or-uio_pci_generic> <BDF>` after identifying the assigned drive. |
| [disk_switch.sh](disk_switch.sh) | Checks device state and switches the configured test disk between driver modes. | Inspect `bash disk_switch.sh --help` for the mode and drive selectors before changing a binding. |
| [pack_results.sh](pack_results.sh) | Builds a results tarball with recordstoreperf binary copies excluded. | From here use `bash pack_results.sh` to package the results selection. Check its usage for individual run-directory options. |
| [clean_results.sh](clean_results.sh) | Cleans generated artifacts in results/. | Read the selected result path and preserve the evidence before using the cleanup function. |
| [utils.sh](utils.sh) | Provides shared case, environment and drive utility functions. | Sourced by the workload and orchestration scripts. |

## Subdirectories

- [Recordstoreperf run configuration](config/README.md)
- [Recordstoreperf workload library](lib/README.md)
- [Recordstoreperf NUMA checks](numa/README.md)
- [Full recordstoreperf case definitions](test_script/README.md)
- [Quick recordstoreperf case definitions](test_script_quick/README.md)
- [Recordstoreperf case utilities](tools/README.md)
