# Recordstoreperf case utilities

Run these helpers from the parent package root (`recordstoreperf_tools/`) with the same `config/disk.conf` used by the main workload.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [case22_data_retention.sh](case22_data_retention.sh) | Case 22 Data Retention helper calling parent `env_check.sh`, `disk_bind_one_disk.sh`, `run_tests.sh`, and `pack_results.sh`. | Modes: `--precheck <dev>`, `--bind-uio <dev>`, `--day0 <dev>` (writes via `fio_clean`), `--day <dayN> <dev>` (read-only), `--pack [dev]`. Options: `--r0-gb`, `--r1-gb`, `--runtime` (default `300`), `--warmup-nogc` (`300`), `--warmup-withgc` (`120`), `--out-dir`, `--operator`, `--ticket`, `--note`, `--dry-run`. |
| [numa_topo.sh](numa_topo.sh) | Read-only NUMA/NVMe topology inspector and physical-core CPU mask recommender (Linux). | `bash tools/numa_topo.sh [-c <cpu-list>] [--cores-per-disk 1] [--all] [--include-smt] [--reserve 0] [-o report.txt]`. |
| [pin_hot_threads.sh](pin_hot_threads.sh) | Re-pins hot `recordstoreperf` threads exceeding a CPU threshold. | Legacy: `sudo bash tools/pin_hot_threads.sh [cpu] [proc] [interval] [thresh%]`. Config mode: `sudo bash tools/pin_hot_threads.sh --disk-conf [-c config/disk.conf] [-i 5] [-s 5] [-t 80]`. |
