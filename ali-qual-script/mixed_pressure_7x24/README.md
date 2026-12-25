# Mixed 7×24 pressure

Runs background CPU, memory, and filesystem storage pressure under one launcher. The storage path can wipe, partition, and format configured test disks.

## Working directory and dependencies

- Run as `root` on the Linux SUT from `ali-qual-script/mixed_pressure_7x24/` (the script resolves `mixed_pressure.conf` and `mixed_pressure_7x24_logs/` relative to its own directory).
- Required tools: `bash`, `bc`, `dmidecode`, `fio` (default strict check expects `3.13`), `stress-ng` (with `--vm`). Optional: `ipmitool` (BMC monitoring), `perf` (memory bandwidth monitoring), `memtester` (when `MEM_TOOL=memtester` or `auto`).
- Line endings are LF-only.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [mixed_pressure_7x24.sh](mixed_pressure_7x24.sh) | Starts, checks, or stops the 7×24 mixed pressure job. | `bash mixed_pressure_7x24.sh --help` prints full usage and options (exits `1` before running any action). Commands: `start`, `stop`, `status`. |
| [mixed_pressure.conf.example](mixed_pressure.conf.example) | Example configuration selecting system disks, test disks, memory mode, and safety flags. | Copy to `mixed_pressure.conf` alongside the script and set `SYSTEM_DISKS` before launching. |

## Outputs and test-system changes

- Logs, monitoring CSVs (`perf_monitor.csv`, `cpu_freq_monitor.csv`, `mem_bw_monitor.csv`), snapshots, and `pressure_performance_report.txt` are written under `mixed_pressure_7x24_logs/`.
- `start` disables swap (restored on `stop`), protects `SYSTEM_DISKS` (required), optionally prepares/formats `FIO_DISKS` (when `ALLOW_AUTO_PREPARE=true` or confirmed interactively), mounts test filesystems under `FIO_MOUNT_BASE` (default `/mnt/fio_pressure`), and starts `fio`, `stress-ng`/`memtester`, and background monitors.
- `stop` stops workers, collects closing logs, restores swap, unmounts test filesystems, and generates the report. A failed cleanup leaves `.cleanup_failed` and `.stopping` flags that block the next `start` until verified and removed manually.

## References

- [Workflow, configuration reference, and evidence paths (Chinese)](mixed_pressure_7x24_usage.md)
- [Example case configuration](mixed_pressure.conf.example)
