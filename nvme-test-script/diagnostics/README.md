# NVMe topology and stall diagnostics

The inventory script maps controller paths to PCI and NUMA topology. The stall collector reproduces the recorded read-only observation on the P7A40 test setup.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvmenuma.sh](nvmenuma.sh) | Prints NVMe topology and NUMA locality from sysfs. | `bash nvmenuma.sh` on the Linux host. Use the results to select placement for the assigned devices. |
| [stall_collect_20261014.sh](stall_collect_20261014.sh) | Captures PCIe, block and system log evidence of the recorded stall case. | Review its specific slot/host context before running on the matching system. Keep the script output with the incident evidence. |
