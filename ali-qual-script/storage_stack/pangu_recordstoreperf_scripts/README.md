# Pangu NVMe workloads

The standalone random-read case and the recordstoreperf tools suite exercise Pangu-oriented storage workloads. The vendor executable and its runtime dependencies are supplied separately.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Pangu_rand_read.sh](Pangu_rand_read.sh) | Runs the Pangu random read path against the selected NVMe namespace. | From this directory run `sudo bash Pangu_rand_read.sh <device> [offset-GiB]` with the matching runtime and target. The script defaults the starting offset to 100. |

## Subdirectories

- [Recordstoreperf case orchestration](recordstoreperf_tools/README.md)
