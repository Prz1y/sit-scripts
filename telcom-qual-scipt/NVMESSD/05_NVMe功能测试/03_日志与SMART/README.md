# NVMe log and SMART cases

Uses nvme-cli to capture controller SMART/log pages and associated system evidence. Each script has its own configured target selection.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_get_log_test.sh](nvme_get_log_test.sh) | Collects NVMe get-log output for the selected namespaces. | Set the assigned device list before `sudo bash nvme_get_log_test.sh` and keep the dated output folder. |
| [nvme_smart_test.sh](nvme_smart_test.sh) | Queries SMART information and organizes it by machine and device. | Review the target settings before `sudo bash nvme_smart_test.sh`. |
