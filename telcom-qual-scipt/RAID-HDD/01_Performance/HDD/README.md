# RAID/HDD performance matrix

Use the main HDD driver with an approved configuration or the original JBOD/12 single-drive RAID0 persistent workflow. The case configs select the drive IDs, cache policy and destructive I/O matrix.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [hdd_fio_test.sh](hdd_fio_test.sh) | Main HDD FIO driver and report generator. | `bash hdd_fio_test.sh <verified.conf>` or `--resume <original-result-dir>` as described in the parent guide. |
| [launch_jbod.sh](launch_jbod.sh) | Verifies the recorded JBOD layout and starts its worker in tmux. | Deploy in the recorded work directory with its approved devices, preparation and baseline evidence. |
| [worker_jbod.sh](worker_jbod.sh) | Runs smoke and full HDD JBOD workload stages and snapshots. | Invoked by launch_jbod.sh with the matching HDD driver and config. |
| [launch_raid0.sh](launch_raid0.sh) | Verifies the recorded single-drive RAID0 layouts and starts their worker. | Deploy in the recorded work directory with the prepared VDs and case baseline. |
| [worker_raid0.sh](worker_raid0.sh) | Runs the HDD RAID0 smoke and full matrix. | Invoked by launch_raid0.sh with the matching case config. |

## References

- [Original HDD/SSD performance procedures, layouts and outputs](../README.md)
