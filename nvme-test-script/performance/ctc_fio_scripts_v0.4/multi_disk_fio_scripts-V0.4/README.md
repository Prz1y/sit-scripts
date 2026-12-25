# CTC parallel raw-device FIO

Requires libaio, FIO, nvme-cli and smartmontools as applicable. Workload scripts act on raw drives, including preconditioning writes. The original README describes the device selections and output workflow.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [raw_disk_fio_test.sh](raw_disk_fio_test.sh) | Main raw-device FIO workload implementation. | Use through the media-specific launchers or its own printed usage with an approved drive. |
| [ssd_raw_fio_test.sh](ssd_raw_fio_test.sh) | Runs the raw SSD performance profile for one device. | `sudo bash ssd_raw_fio_test.sh <device-name>`. |
| [hdd_raw_fio_test.sh](hdd_raw_fio_test.sh) | Runs the raw HDD performance profile for one device. | `sudo bash hdd_raw_fio_test.sh <device-name>`. |
| [ssd_fio_stress_test.sh](ssd_fio_stress_test.sh) | Runs the corresponding SSD stress profile. | `sudo bash ssd_fio_stress_test.sh <device-name>`. |
| [hdd_fio_stress_test.sh](hdd_fio_stress_test.sh) | Runs the corresponding HDD stress profile. | `sudo bash hdd_fio_stress_test.sh <device-name>`. |
| [run_parallel_disk.sh](run_parallel_disk.sh) | Starts the media-specific parallel run across the selected device set. | Review its device group options and exclusions before launching the selected mode. |
| [only_precondition_for_multi_ssd.sh](only_precondition_for_multi_ssd.sh) | Supplies the raw multi-SSD preparation phase. | Set the approved SSD targets and review the preconditioning write workload before using this stage. |
| [nvme_raw_fio_test_with_cpubind.sh](nvme_raw_fio_test_with_cpubind.sh) | Runs NVMe read/write cases with automatic CPU placement. | `sudo bash nvme_raw_fio_test_with_cpubind.sh <device-name>`. |
| [cpubind_for_running_parallel_nvme.sh](cpubind_for_running_parallel_nvme.sh) | Starts the parallel NVMe case with CPU placement. | Review its device/CPU map and keep the per-device runner with it. |
| [multi_disk_log_filter.sh](multi_disk_log_filter.sh) | Converts the raw multi-device outputs to summaries. | Run on the completed output set using the filter format in the upstream guide. |

## References

- [Upstream per-device, parallel and log-filter usage](README.txt)
