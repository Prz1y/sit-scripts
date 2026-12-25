# Disk performance and latency

FIO workloads for raw HDDs, SSDs and NVMe namespaces. The fixed workload scripts keep their target lists in the input section and write summaries next to the script or into the explicitly named result directory.

## How to use

Inspect the selected devices in the script before starting. Write workloads overwrite `/dev` targets. Use the ezFIO folder for the Linux/Windows runner and spreadsheet tools.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [disk_latency_sweep.sh](disk_latency_sweep.sh) | Runs FIO sequential (128K) and random (4K) tests over non-system drives and scans OS logs (`/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallback, plus `/var/log/mcelog` and `dmesg`). | `sudo bash disk_latency_sweep.sh --mode=single` uses the first eligible drive. `--mode=all` is the default and selects all eligible non-system drives. Defaults: `NUMJOBS=1`, `IODEPTH=1`, `RUNTIME=60`, `SIZE=10G`. Set `SYS_DISK_MANUAL` when needed. Output is `./fio_results/` (`log_check.txt`). |
| [hd-fioprf-1024ksqrw-4krdQD32.sh](hd-fioprf-1024ksqrw-4krdQD32.sh) | Runs four HDD workloads including 1024K sequential and 4K random read at QD32. | Set the raw-drive array, then `sudo bash hd-fioprf-1024ksqrw-4krdQD32.sh`. Output is `disk_test_results.txt`. |
| [hd-fioprf-128k-4k-prf.sh](hd-fioprf-128k-4k-prf.sh) | Runs HDD warm-up and six 128K/4K performance profiles. | Set the raw-drive array, then `sudo bash hd-fioprf-128k-4k-prf.sh`. Output is `disk_test_results.txt`. |
| [ssd-fioprf-4krrw-128ksrw-latency-test.sh](ssd-fioprf-4krrw-128ksrw-latency-test.sh) | Runs 4K random read/write, 128K sequential read/write, and 1024K sequential read/write (no separate latency phase despite the filename). | Set `DISKS` (default `sdb..sdg`) and `TEST_TIME` (default `10` s), then `sudo bash ssd-fioprf-4krrw-128ksrw-latency-test.sh`. Output is `ssd_test_results_<timestamp>.txt` in the script directory. |

## Subdirectories

- [ezFIO cross-platform device tests](ezFIO-MOD/README.md)
