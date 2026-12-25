# NVMe bay and status LEDs

Tests Location and (when enabled) Fault LEDs on NVMe bays via IPMI raw BDF commands and captures I/O, device, and system logs.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_led_status_test.sh](nvme_led_status_test.sh) | Runs interactive LED status cases (cases 1-10) with optional read I/O activity (`fio` or `dd` fallback). | Export `BMC_IP`, `BMC_USER`, and `BMC_PASS` (required), optionally `FAULT_LED_SUPPORTED=1` (default `0`, skips Fault-only cases 3/8/9), then run `bash nvme_led_status_test.sh [--dryrun]`. |

## Notes

- **Dependencies**: `bash`, `ipmitool` (lanplus), optional `fio` (falls back to `dd` for case 6 read I/O).
- **Outputs**: Creates `nvme_led_status_result_<timestamp>/` beside the script containing `run_log.txt`, `result_summary.log`, `nvme_device_info.log`, `dmesg.log`, `sel.log`, and `messages.log` (collected from `/var/log/messages`, falling back to `/var/log/syslog`, then `journalctl --no-pager`).
- **Behavior**: Enforces a 1-second delay between IPMI LED commands in `led_bdf` / `led_bdf_query` to avoid dropped commands. Note that comment headers retain historical platform findings; runtime credentials must always be supplied via environment variables.
