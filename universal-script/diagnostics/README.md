# Platform evidence and headers

Collect kernel build headers, host logs, or PPU telemetry for an assigned Linux host. These are separate collection tasks.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [collect_kernel_headers_minimal.sh](collect_kernel_headers_minimal.sh) | Copies the minimal files needed from a kernel header/build tree. | `bash collect_kernel_headers_minimal.sh -i <kernel-build-dir> -o <output-dir> [-a <arch>] [-f] [--with-config]`. Use `-h`/`--help` for details. |
| [collect_system_logs.sh](collect_system_logs.sh) | Collects `dmesg`, system logs, MCE/EDAC/ACPI BERT evidence, and hardware summary, then writes a `.tar.gz` archive (LF line endings). | `sudo bash collect_system_logs.sh [output-dir]` (default: `/tmp/system_logs_<hostname>_<timestamp>`). Checks `/var/log/messages` and `/var/log/syslog` (including rotated files), falling back to `journalctl --no-pager -o short-iso`. |
| [collect_ppu_monitor.sh](collect_ppu_monitor.sh) | Starts 4 parallel `ppudbg` telemetry streams (`ce_cu_stress`, `power_info`, `icn_info`, `video_info`) per configured PPU device. | Edit `DEVICES=(0 1)` and `LOG_DIR="ppu_stream_logs"` inside the script if needed, then run `bash collect_ppu_monitor.sh` on a host with `ppudbg`. Stop with Ctrl+C. |
