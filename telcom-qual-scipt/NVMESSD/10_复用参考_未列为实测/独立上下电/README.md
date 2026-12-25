# Independent NVMe slot power reference

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_power_cycle_test.sh](nvme_power_cycle_test.sh) | Runs the recorded independent slot power off/on case with `fio` mixed I/O, SMART, and link-speed checks. | `sudo bash nvme_power_cycle_test.sh --dryrun` to preview, or `--go [--rounds <N>]` to execute (`--rounds` defaults to `5`). |

## Notes

- **Dependencies**: Root privileges, `bash`, `nvme-cli`, `fio`, `lspci` (`pciutils`).
- **Targets**: Uses recorded slot/BDF mappings inside the script (`nvme0` and `nvme1`); verify physical slot wiring and target identities before running with `--go`.
- **Outputs**: Writes to `/tmp/result/` (`run_log.txt`, `result_summary.log`, `dmesg.log`, `messages.log`, per-round SMART and FIO logs). `messages.log` checks `/var/log/messages` first, falling back to `/var/log/syslog`, then `journalctl --no-pager`.
