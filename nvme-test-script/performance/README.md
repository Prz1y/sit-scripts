# NVMe and CTC FIO performance

The CTC packages keep different test matrices, preconditioning and result processing together. The standalone NVMe entry adds NUMA-related FIO placement.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ssd-fioprf-fornvme-4krrw-128ksrw-latency-test.sh](ssd-fioprf-fornvme-4krrw-128ksrw-latency-test.sh) | Runs the SSD FIO random/sequential matrix with NUMA binding. | Set the NVMe targets, node/core placement and duration in the script, then `sudo bash ssd-fioprf-fornvme-4krrw-128ksrw-latency-test.sh` on the assigned machine. |

## Subdirectories

- [CTC FIO V0.4](ctc_fio_scripts_v0.4/README.md)
- [CTC JEDEC 219 FIO workloads](ctc_jedec219_fio/README.md)
