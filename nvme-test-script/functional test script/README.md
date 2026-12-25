# NVMe functional checks

The seven entries are separate case workflows. Use the selected drive identity, firmware files, or physical slot mapping required by that case. Firmware, format/erase and hotplug modes can change drive state.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme-fw-upgrade-downgreade-test-no-io.sh](nvme-fw-upgrade-downgreade-test-no-io.sh) | Writes and activates firmware versions without a concurrent I/O workload. | Prepare the approved firmware images and verify the target setting before `sudo bash nvme-fw-upgrade-downgreade-test-no-io.sh`. Output is `fw_test_<timestamp>/` in script dir. |
| [nvme_driver_visible_check.sh](nvme_driver_visible_check.sh) | Checks Linux NVMe driver visibility and enumerated devices. | `sudo bash nvme_driver_visible_check.sh` on the test host with nvme-cli installed. |
| [nvme_hotplug_unified.sh](nvme_hotplug_unified.sh) | Exercises paired-device NVMe hotplug using the mode and loop count. | `sudo bash nvme_hotplug_unified.sh <device-A> <device-B> <mode> <loops>`. It can re-create partitions/filesystems and write test data. |
| [nvme_info_query.sh](nvme_info_query.sh) | Collects controller identity and other drive details, grouped by capacity. | `sudo bash nvme_info_query.sh` with nvme-cli, lspci and lsblk available. |
| [nvme_log_query_test.sh](nvme_log_query_test.sh) | Queries NVMe error, SMART and generic log information for configured namespaces. | Verify the fixed drive list before `sudo bash nvme_log_query_test.sh`. Output is `nvme_log_query_logs_<timestamp>/` in script dir. |
| [nvme_secure_erase_test.sh](nvme_secure_erase_test.sh) | Performs full-disk erase (`nvme format -s 1 --force`) and records verification/hex data. | Verify the configured target and erase mode before `sudo bash nvme_secure_erase_test.sh`. Output is `NVME_AUDIT_<timestamp>/`; store off tested media. |
| [nvme_slot_power_test.sh](nvme_slot_power_test.sh) | Runs slot power cycles using Linux PCI slot power controls. | Match the configured PCI slots to the test-drive identities, choose the loop settings, then use `sudo bash nvme_slot_power_test.sh`. Output is `nvme_physical_test_<timestamp>/`. |
