# RAID/SATA SSD performance matrix

This copy extends the HDD driver with SSD preconditioning. Choose the JBOD, four-VD or 12-RAID0 configuration and verified mapping that matches the test.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [hdd_fio_test.sh](hdd_fio_test.sh) | Runs the SSD-extended FIO matrix and report output. | `bash hdd_fio_test.sh <verified-ssd.conf>` in the deployed working directory. Confirm that the selected configuration uses the case's required preconditioning and safe device set. |

## Subdirectories

- [Twelve independent RAID0 SSDs](12RAID0/README.md)
- [Four-VD SSD performance](4VD/README.md)
- [Twelve-SSD JBOD test](JBOD/README.md)

## References

- [Original deployment and persistent-run commands](../README.md)
