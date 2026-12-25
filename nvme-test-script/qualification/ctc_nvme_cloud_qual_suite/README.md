# CTC cloud NVMe qualification

The FIO performance flow and the functional case runner are separate. Review the active targets and formatting options before the performance run.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_cloud_qual_suite_single.sh](nvme_cloud_qual_suite_single.sh) | Runs NVMe cloud workload modes and generates the raw results and XLSX report. | Set the script's device list, runtime, NUMA mode, preconditioning and output settings before `sudo bash nvme_cloud_qual_suite_single.sh`. |
| [nvme_fio_engine.py](nvme_fio_engine.py) | Supplies a standalone FIO engine for the matching cloud performance workload. | Inspect `python3 nvme_fio_engine.py --help` and supply the device, runtime, raw and workbook arguments when using this entry directly. |

## Subdirectories

- [CTC functional test runner](tools/README.md)
