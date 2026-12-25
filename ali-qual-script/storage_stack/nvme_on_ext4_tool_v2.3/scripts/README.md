# Ext4 runner and configuration

This directory contains config variants, case generation, preflight and the old run/result scripts. Select the configuration for the running kernel and test type. Device setup can partition and format NVMe media.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_test.py](run_test.py) | Reads the config, selects the baseline, prepares the device and runs the test. | From here use `python2 run_test.py --config <config-file> -b <platform>`. `--c` invokes its cleanup operation. |
| [parse_result.py](parse_result.py) | Parses output and compares the passed baseline and case data. | Use `python2 parse_result.py -h` for `-b`, `-c` and `-t`. Pass the baseline paths and result inputs that belong to the same case. |
| [pre_check.py](pre_check.py) | Checks platform, prerequisites and existence of the baseline before test execution. | Called through `run_test.py` with the active JSON configuration. |
| [create_fio_cases.py](create_fio_cases.py) | Builds FIO jobs from the case configuration and selected NVMe device. | Use through the runner with the generated test directory and case settings. |
| [nvme_ssd.py](nvme_ssd.py) | Handles NVMe geometry, partitions and setup for the test. | Imported by the runner. Its format and partition paths affect the chosen test device. |
| [utils.py](utils.py) | Provides source dependency, output and baseline helpers. | Imported by the main workflow and parser. Keep it with the designated V2.3 scripts. |
