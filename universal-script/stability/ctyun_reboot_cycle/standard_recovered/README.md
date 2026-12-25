# Recovered reboot-cycle source

This source snapshot contains the Tianyi Cloud reboot, DC, and AC launcher with its matching check and information routines. Use its own option handling and configuration as one set.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctyun_cycle_launch.sh](ctyun_cycle_launch.sh) | Runs and resumes a selected stability cycle (`tty1` auto-login and `/etc/profile` hook). | Review `bash ctyun_cycle_launch.sh --help`. Flags: `-p`/`--power=ac\|dc\|reboot`, `-l`/`--loop=N`, `--flag=run\|cycle`, `-m`/`--mem`, `--disk=NAME1,NAME2\|all`, `--enccard`, `-d`/`--debug=disk\|nic`, `-V`/`--version`, `-?`/`--help`, `--usage`. Clears `/var/log/messages` (falling back to `/var/log/syslog`, then `journalctl --rotate`). Dependency-check hints print `yum install` names (install equivalent `apt`/`dnf` packages on Debian/Fedora). |
| [ctyun_system_check.sh](ctyun_system_check.sh) | Captures and compares per-cycle system evidence (dmesg, system logs, SDR/SEL, SMART, RAID, Ethernet, NIC, PCIe). | Invoked by the same directory's launcher (`-m cycle -p <loop>`). System log capture checks `/var/log/messages` -> `/var/log/syslog` -> `journalctl --no-pager -o short-traditional` before clearing/rotating. |
| [ctyun_system_info.sh](ctyun_system_info.sh) | Captures hardware and OS baseline state. | Invoked with the launcher's matching working directory and case files. |
| [enccard_load.sh](enccard_load.sh) | Loads `qcsm.ko` and `qcsm_ioctl.ko` for the card mode present in the recovered sources. | Use only for the corresponding card case and its installed kernel-matched driver modules. |

## Notes

- Output logs are saved under `/home/root/<product-serial>/cycle_test/` and archived to the working directory at completion.
- Known pre-existing vendor logic issues exist in `ctyun_system_check.sh` (`dmesg_counter`/`messages_counter` reset inside whitelist loops, duplicated `nvme_warn` check and missing `${log_dir}/` prefix on NVMe SMART grep, `pmc_${index}` instead of `pmc_${index1}`). Review raw logs alongside PASS/FAIL summaries.
