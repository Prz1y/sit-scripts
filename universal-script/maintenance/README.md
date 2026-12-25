# OS log cleanup

This is the log cleanup task used when preparing a separate test window (LF line endings).

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [os-log-clean.sh](os-log-clean.sh) | Rotates/vacuums `journalctl`, truncates `/var/log/*.log` and service logs (`auth.log`, `syslog`, `messages`, `secure`, `kern.log`, `wtmp`, `btmp`, `lastlog`, `audit`, `ipmitool.log`), deletes compressed/rotated logs under `/var/log`, clears `dmesg`, and removes `/tmp/sit-kit*.log*` and `/tmp/sit-kit-test*`. | **Destructive**: archive existing evidence first, then run `sudo bash os-log-clean.sh` only on assigned lab/RD hosts where diagnostic log loss is acceptable. |
