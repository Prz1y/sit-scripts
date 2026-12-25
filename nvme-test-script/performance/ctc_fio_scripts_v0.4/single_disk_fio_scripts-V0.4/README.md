# CTC single-device FIO

Requires FIO and the applicable device monitoring tools. Use the SSD or HDD wrapper and keep generated logs beside the result filters.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [disk_fio_test.sh](disk_fio_test.sh) | Core single-drive FIO workload runner. | Use the matching bare-device wrapper or supply the device and options documented in the file. |
| [bare_ssd_test.sh](bare_ssd_test.sh) | Runs the SSD performance traversal. | `sudo bash bare_ssd_test.sh <device-name>` for the assigned SATA/SAS or NVMe SSD. |
| [bare_ssd_stress_test.sh](bare_ssd_stress_test.sh) | Runs sustained SSD pressure. | `sudo bash bare_ssd_stress_test.sh <device-name>`. |
| [bare_hdd_test.sh](bare_hdd_test.sh) | Runs HDD performance traversal. | `sudo bash bare_hdd_test.sh <device-name>`. |
| [bare_hdd_stress_test.sh](bare_hdd_stress_test.sh) | Runs sustained HDD pressure. | `sudo bash bare_hdd_stress_test.sh <device-name>`. |
| [single_disk_traversal_log_filter.sh](single_disk_traversal_log_filter.sh) | Core parser for single-device traversal output. | Use with the expected raw log files and the matching drive-specific result-filter wrapper. |
| [result_single_ssd_traversal_log_filter.sh](result_single_ssd_traversal_log_filter.sh) | Converts SSD test results into the named CSV summary. | From the log directory use `bash result_single_ssd_traversal_log_filter.sh <device-name>` with the helper present. |
| [result_single_hdd_traversal_log_filter.sh](result_single_hdd_traversal_log_filter.sh) | Converts HDD test results into the named CSV summary. | From the log directory use `bash result_single_hdd_traversal_log_filter.sh <device-name>` with the helper present. |

## References

- [Upstream workload and result-filter examples](README.txt)
