# Ext4 runner and configuration

This directory contains config variants, case generation, preflight, and the frozen Alibaba Python 2 runner/parser scripts. Select the configuration matching the running kernel and test type. Device setup can partition and format NVMe media.

## Scripts

| Script | Purpose | Use |
| --- | --- | --- |
| [run_test.py](run_test.py) | Frozen Python 2 runner: reads config, selects baseline, prepares device, and executes tests. | `python2 run_test.py --config <config-file> -b {hygon,intel,kunpeng}` (`--c` cleans test files). |
| [parse_result.py](parse_result.py) | Frozen Python 2 parser: compares run results against a baseline directory. | `python2 parse_result.py -b <baseline-dir> [-c <current-dir>] [-t]` (`-c` defaults to `../results/performance`; `-t` enables baseline comparison). |
| [pre_check.py](pre_check.py) | Checks platform, prerequisites, and baseline existence before execution. | Called through `run_test.py` with the active JSON configuration. |
| [create_fio_cases.py](create_fio_cases.py) | Generates FIO jobs from the case configuration and selected NVMe device. | Called through `run_test.py` with the generated test directory and case settings. |
| [nvme_ssd.py](nvme_ssd.py) | Handles NVMe geometry, partitioning, and setup. | Imported by `run_test.py`. Partition/format paths modify the selected test device. |
| [utils.py](utils.py) | Provides dependency, output, and baseline helpers. | Imported by the runner and parser. |

## Configuration files

All JSON configs use `offline: true`, `generate: true`, `output_csv_file: fio_results.csv`, and relative case trees `../tests/performance` and `../tests/stability` (supply the matching original runtime bundle separately).

| Config file | `type` | `run` | `result_dir` | `exec_cmp` | Notes |
| --- | --- | --- | --- | --- | --- |
| [case_config.json](case_config.json) | — | — | — | — | Defines `stability`, `performance`, and `warm_up` case parameters. |
| [config.json](config.json) | `performance` | `false` | `../results` | — | Generate-only template; includes `gunplot` and `smartmontools` fields. |
| [config_performance.json](config_performance.json) | `performance` | `true` | `../results/performance` | `true` | Linux 4.19 performance run comparing against `../baseline/`. |
| [config_performance_kernel_510.json](config_performance_kernel_510.json) | `performance` | `true` | `../results/performance` | `true` | Linux 5.10 performance run (`g++version: 10.2.1`) comparing against `../baseline/`. |
| [config_stability.json](config_stability.json) | `stability` | `true` | `../results/stability` | `false` | Linux 4.19 stability run (no baseline comparison). |
| [config_stability_kernel_510.json](config_stability_kernel_510.json) | `stability` | `true` | `../results/stability` | `false` | Linux 5.10 stability run (`g++version: 10.2.1`, no baseline comparison). |

> Note: `run_test.py` and `parse_result.py` are preserved read-only as documented Alibaba vendor Python 2 scripts.
