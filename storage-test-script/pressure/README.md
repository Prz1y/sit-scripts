# FIO drive pressure

Workload launchers for selected disks, extended pressure and MR9560-8i combined pressure. FIO write modes use the assigned test devices.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [IO_Stress.sh](IO_Stress.sh) | Starts disk I/O pressure and maintains logs for each positional drive (`TOTAL_ITERATIONS=288`, `SLEEP_INTERVAL=60`). | `sudo bash IO_Stress.sh <disk1> [disk2 ...]` using bare names such as `sdb sdc`. Output is `IO_stress_<disk>.txt`. |
| [fio_simple_stress.sh](fio_simple_stress.sh) | Runs one long FIO `randrw` 50/50 4K job (`DURATION=30000`, default `filename=/dev/sdb`). | Edit `filename` and `DURATION` in the script before `sudo bash fio_simple_stress.sh`. Output is `fio_stress_<YYYYMMDD_HHMM>.log`. |
| [fio_stress_48h.sh](fio_stress_48h.sh) | Runs timed drive pressure (`DATA_DISK="sdc"` default, excludes OS disk) with SMART and system evidence (`/var/log/messages` / `journalctl` capture). | Preview with `sudo bash fio_stress_48h.sh --dryrun`. Flags: `--duration <H>` (default `48`), `--output <DIR>` (default auto-generated), `-h`/`--help`. |
| [stress_fio_merged_48h.sh](stress_fio_merged_48h.sh) | Runs combined machine pressure (`stress`, `nmon`, BMC temp, link rate check) and FIO against SSDs behind an MR9560-8i. System log capture checks `/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` (clears dmesg, SEL, and messages/syslog if present). | Defaults: `TEST_DURATION="48h"`, `FIO_RUNTIME="2h"`, `FIO_ROUNDS=6`, `MEM_PERCENT=90`, `STRESS_CPU=4`, `DATA_DISK="sda"` (verify target before running!). Output base is `/tmp/stress_test_48h`. |
