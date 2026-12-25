# Reboot cycles with encryption-card checks

Uses the Tianyi Cloud reboot controller with optional encryption-card tests. It configures `tty1` auto-login and `/etc/profile` entries for restart recovery (with backup/restore). The card drivers and `/usr/local/bin/bench` are target dependencies.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctyun_cycle_launch.sh](ctyun_cycle_launch.sh) | Configures and runs the selected reboot, DC, or AC cycle and resumes after boot. | Review `bash ctyun_cycle_launch.sh --help`. Flags: `-p`/`--power=ac\|dc\|reboot`, `-l`/`--loop=N`, `--flag=run\|cycle`, `-m`/`--mem`, `--disk=NAME1,NAME2\|all`, `--enccard`, `-d`/`--debug=disk\|nic`, `-V`/`--version`, `-?`/`--help`, `--usage`. Clears `/var/log/messages` (falling back to `/var/log/syslog`, then `journalctl --rotate`). Dependency-check hints print `yum install` names (install equivalent `apt`/`dnf` packages on Debian/Fedora). |
| [ctyun_system_check.sh](ctyun_system_check.sh) | Takes and compares per-cycle dmesg, system logs, BMC SDR/SEL, disk SMART, RAID, Ethernet, NIC, and PCIe checks. | Called by the cycle launcher (`-m cycle -p <loop>`). System log capture checks `/var/log/messages` -> `/var/log/syslog` -> `journalctl --no-pager -o short-traditional` before clearing/rotating. |
| [ctyun_system_info.sh](ctyun_system_info.sh) | Captures a machine hardware baseline (`dmidecode`, etc.). | Used by the cycle launcher from the same edition. |
| [enccard_load.sh](enccard_load.sh) | Loads the encryption-card kernel modules (`qcsm.ko`, `qcsm_ioctl.ko`) for an approved card test. | Use the installed kernel-matched modules with `--enccard` mode. |

## Notes

- Output logs are saved under `/home/root/<product-serial>/cycle_test/` and archived to the working directory at completion.
- Known pre-existing vendor logic issues exist in `ctyun_system_check.sh` (`dmesg_counter`/`messages_counter` reset inside whitelist loops, duplicated `nvme_warn` check and missing `${log_dir}/` prefix on NVMe SMART grep, `pmc_${index}` instead of `pmc_${index1}`). Review raw logs alongside PASS/FAIL summaries.

## References

- [Original encryption-card package notes](README_%E8%AF%B4%E6%98%8E.txt)
