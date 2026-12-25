# OS driver evidence

Collects read-only in-band compatibility evidence for component driver loading on the test OS. Line endings are LF-only.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [drv_check.sh](drv_check.sh) | Records storage, network, PCI, SMBIOS, and kernel module evidence. | Run `sudo bash drv_check.sh` on the Linux test host. |

## Dependencies and outputs

- Uses `dmesg`, `lspci`, `lsblk`, `fdisk`, `ip`, `ethtool`, `dmidecode`, `lscpu`, `free`, and `lsmod`; `nvme-cli` and `lsscsi` are optional (notes missing status in logs if absent).
- Output directory is fixed at `/root/drv_check_194/` and files from earlier runs are overwritten. Key outputs: `host_info.log`, `dmesg_full.log`, `dmesg_driver_load.log`, `lspci_*.log`, `nvme_list.{log,json}`, `nvme_detail.log`, `lsblk.log`, `lsscsi.log`, `fdisk_l.log`, `nic_inventory.log`, `dmidecode_*.log`, `lscpu.log`, `free.log`, `lsmod_key.log`, and `summary_counts.txt`.
- Makes no configuration changes to the test system (read-only collection). Note that the script header comment references `drv_check_194.sh` from its original deployment path.
