# Recordstoreperf case utilities

From the parent package run selected helper steps with the same disk configuration used by the main workload. The data-retention tool has both read-only and write preparation modes.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [case22_data_retention.sh](case22_data_retention.sh) | Runs data-retention precheck, preparation and day-by-day read/write stages. | From the suite root use `sudo bash tools/case22_data_retention.sh --precheck <device>` before the authorized case 22 steps. Follow its mode list for baseline and follow-up stages. |
| [numa_topo.sh](numa_topo.sh) | Prints node and CPU locality data for the run configuration. | Use `bash tools/numa_topo.sh` from the suite root to review placement. |
| [pin_hot_threads.sh](pin_hot_threads.sh) | Applies the configured CPU affinity to active recordstoreperf workload threads. | Run from the suite root with the selected core/process inputs or `--disk-conf` and the approved configuration. |
