# NVMe open-source tool cases

Runs the workbook's nvme-cli commands. The listed options include both read-only queries and device-changing operations.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_tools_test.sh](nvme_tools_test.sh) | Exercises the selected nvme-cli subcase and records the output. | `sudo bash nvme_tools_test.sh list` selects the device-list query. Read the script's usage for other cases and use the assigned drives for reset/format operations. |
