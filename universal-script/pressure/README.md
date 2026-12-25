# Whole-server pressure

These Linux entries exercise CPU, memory and, where enabled, raw NVMe devices. They use the durations and target selection configured in each script.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ltp_stress_server.sh](ltp_stress_server.sh) | Drives CPU, memory (`stress-ng` or `python3` fallback), disk, and optional networking loads using LTP (`LF` line endings). | Edit script variables `LTPROOT` (default `/opt/ltp`), `DURATION` (default `24h`), and `ENABLE_NETWORK` (default `false`) inside the script, then run `sudo bash ltp_stress_server.sh`. Clears journal logs and old `/tmp` stress artifacts; saves results and post-run `journalctl`, `/var/log/messages`, and `/var/log/syslog` under `/tmp/ltp_stress_<timestamp>/`. |
| [stress-ng.sh](stress-ng.sh) | Repeatedly runs `stress-ng` memory and CPU pressure in 600-second rounds up to the configured total duration. | Edit script variables `DURATION` (default `30000` s) and `VM_PERCENT` (default `90`) inside the script, then run `bash stress-ng.sh` with `stress-ng` installed. Writes `stress-ng_<timestamp>.log` in the current directory. |
| [stress_fio_all.sh](stress_fio_all.sh) | Pairs host CPU/memory load (`stress-ng`, falling back to `stress`) with raw NVMe `fio` pressure (`nvme-cli` optional for info collection). | Run `sudo bash stress_fio_all.sh dryrun` to confirm discovered targets, then `start`, `status`, or `stop`. Logs, PID, state, and lock files are written beside the script. |
