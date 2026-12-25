# Disk performance and latency

FIO workloads for raw HDDs, SSDs and NVMe namespaces. The fixed workload scripts keep their target lists in the input section and write summaries next to the script or into the explicitly named result directory.

## How to use

Inspect the selected devices in the script before starting. Write workloads overwrite `/dev` targets. Use the ezFIO folder for the Linux/Windows runner and spreadsheet tools.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [disk_latency_sweep.sh](disk_latency_sweep.sh) | Runs FIO latency measurements over device and queue configurations. | `sudo bash disk_latency_sweep.sh --mode=single` uses the first eligible drive. `--mode=all` is the default and selects all eligible non-system drives. Verify detection and set `SYS_DISK_MANUAL` when needed. It writes `fio_results/`. |
| [hd-fioprf-1024ksqrw-4krdQD32.sh](hd-fioprf-1024ksqrw-4krdQD32.sh) | Runs four HDD workloads including 1024K sequential and 4K random read at QD32. | Set the raw-drive array, then `sudo bash hd-fioprf-1024ksqrw-4krdQD32.sh`. Output is `disk_test_results.txt`. |
| [hd-fioprf-128k-4k-prf.sh](hd-fioprf-128k-4k-prf.sh) | Runs HDD warm-up and six 128K/4K performance profiles. | Set the raw-drive array, then `sudo bash hd-fioprf-128k-4k-prf.sh`. Output is `disk_test_results.txt`. |
| [ssd-fioprf-4krrw-128ksrw-latency-test.sh](ssd-fioprf-4krrw-128ksrw-latency-test.sh) | Runs the SSD sequential, random and latency matrix. | Set target devices and warm-up/test durations, then `sudo bash ssd-fioprf-4krrw-128ksrw-latency-test.sh`. It writes a dated SSD result file. |

## Subdirectories

- [ezFIO cross-platform device tests](ezFIO-MOD/README.md)
