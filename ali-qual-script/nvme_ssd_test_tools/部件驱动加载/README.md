# OS driver evidence

Collects in-band compatibility evidence for component driver loading on the test OS.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [drv_check.sh](drv_check.sh) | Records storage, network and PCI driver/device evidence. | Run `sudo bash drv_check.sh` on the test host. The configured output is `/root/drv_check_194/` and the script overwrites files from earlier runs there. |
