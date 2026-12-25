# Recordstoreperf run configuration

Keep these files alongside the parent launchers:

- `disk.conf`: defines `SERIAL_DISK`, `PARALLEL_DISKS`, per-disk physical CPU binding, and `CAPACITY_GB` (read by `run_orchestrate.sh` and `env_check.sh`).
- `test.conf`: bash parameter overrides sourced by `_common.sh` and `run_tests.sh` (fallback `CAPACITY_GB=7680`, `GC_FILL_RATIO=0.80`, and related fill/GC parameters).
- `log.conf`: JSON logger configuration (`AsyncFileSink: WARNING`).
- `VERSION`: bundled config revision (`1.0.4`).

## How to use

Preview the selected case plan from the parent directory with `bash run_orchestrate.sh --conf config/disk.conf --dry-run`.
