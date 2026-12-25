# NVMe SPDK performance

Supply the matching SPDK build, userspace driver/hugepage configuration and assigned target BDFs. Named variants can bind devices to userspace and run write preconditioning.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [spdk_perf_multi.sh](spdk_perf_multi.sh) | Runs parallel SPDK NVMe performance with NUMA placement for Hygon 7493 (LF-normalized). | `bash spdk_perf_multi.sh -h` (`--help`) exits `0` (EXIT trap logs a restore no-op when nothing was modified). Flags: `-d`/`--devices <BDFs>`, `-l`/`--list`, `-y`/`--yes`, `-h`/`--help`. Defaults: `HUGEPAGE_SIZE="1GB"`, `LOG_DIR` = `spdk_perf_logs_<timestamp>/` in script dir. |
| [run_spdk_perf.sh](run_spdk_perf.sh) | Runs selected sequential/random SPDK performance and precondition stages. | Configure the executable, target and lengths under the case guide before `sudo bash run_spdk_perf.sh`. |
| [nvme_bindcpucore_spdk.sh](nvme_bindcpucore_spdk.sh) | Constructs and applies CPU placement for the SPDK test. | Review the selected PCI/NUMA pairing and use it only with the matching test targets and SPDK layout. |
