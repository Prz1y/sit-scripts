# FIO drive pressure

Workload launchers for selected disks, extended pressure and MR9560-8i combined pressure. FIO write modes use the assigned test devices.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [IO_Stress.sh](IO_Stress.sh) | Starts disk I/O pressure and maintains logs for each positional drive. | `sudo bash IO_Stress.sh <disk1> [disk2 ...]`. Supply the device names in the format in the script and review its logfile output. |
| [fio_simple_stress.sh](fio_simple_stress.sh) | Runs one long FIO job and captures its output. | Set the filename and `DURATION` in the script before `sudo bash fio_simple_stress.sh`. Output is `fio_stress_<timestamp>.log`. |
| [fio_stress_48h.sh](fio_stress_48h.sh) | Runs timed drive pressure with SMART and system evidence. | Preview the workload with `sudo bash fio_stress_48h.sh --dryrun`. Set `--duration <hours>` and `--output <dir>` for the approved run. The default duration is 48 hours. |
| [stress_fio_merged_48h.sh](stress_fio_merged_48h.sh) | Runs combined machine pressure and FIO against SSDs behind an MR9560-8i. | Verify the RAID SSD selection and workload configuration before `sudo bash stress_fio_merged_48h.sh`. The default output base is `/tmp/stress_test_48h`. |
