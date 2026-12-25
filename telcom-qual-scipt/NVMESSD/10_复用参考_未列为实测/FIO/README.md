# NVMe FIO reference scripts

The reference FIO scripts precondition, run raw drives or process evidence. Match the workload version, device identities and binding layout to the requested test.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [cpubind_for_running_parallel_nvme.sh](cpubind_for_running_parallel_nvme.sh) | Runs a parallel NVMe FIO workload with CPU placement. | Review the case list and keep the per-device runner beside it for the selected test. |
| [fix_csv.py](fix_csv.py) | Corrects the matching extracted summary CSV. | Set the input and output as expected by the script and run on the completed FIO result set. |
| [multi_disk_log_filter.sh](multi_disk_log_filter.sh) | Filters captured multi-device test output. | Use with its matching FIO log format and the corresponding completed result files. |
| [nvme_raw_fio_test_with_cpubind.sh](nvme_raw_fio_test_with_cpubind.sh) | Runs NVMe FIO with automatic CPU binding. | Use `sudo bash nvme_raw_fio_test_with_cpubind.sh <device-name>` only for the verified test drive. |
| [only_precondition_for_multi_ssd.sh](only_precondition_for_multi_ssd.sh) | Provides the preconditioning-only stage for the selected SSD set. | Review the selected devices and write workload before use. |
| [raw_disk_fio_test.sh](raw_disk_fio_test.sh) | Main raw-device FIO workload reference. | Review the recorded usage and parameters before using with any wrapper. |
| [run_parallel_disk.sh](run_parallel_disk.sh) | Runs the per-device FIO workload in parallel. | Set the selected drive group and configuration before launch. |
