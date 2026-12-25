# CTC cloud NVMe qualification

The FIO performance flow and the functional case runner are separate. Review the active targets and formatting options before the performance run.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_cloud_qual_suite_single.sh](nvme_cloud_qual_suite_single.sh) | Runs NVMe cloud workload modes and generates the raw results and XLSX report. | Defaults: `TEST_MODE="multi"`, `TARGET_DEVS=("/dev/nvme1n1")`, `RUNTIME=300`, `MIX_RUNTIME=1800`, `QOS_RUNTIME=3600`, `DO_SEQ_PRECON="yes"`. Output is `NVME_TEST_<timestamp>/` in the working directory. Review targets before `sudo bash nvme_cloud_qual_suite_single.sh`. |
| [nvme_fio_engine.py](nvme_fio_engine.py) | Supplies a standalone FIO engine for the matching cloud performance workload. | Inspect `python3 nvme_fio_engine.py --help` and supply `--devs`, `--raw_dir`, `--seq_pre`, `--rand_pre`, `--out_excel`, `--model` (defaults: `--runtime 300`, `--mix_runtime 1800`, `--qos_runtime 3600`). |

## Subdirectories

- [CTC functional test runner](tools/README.md)
