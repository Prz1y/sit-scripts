# Platform evidence and headers

Collect kernel build headers, host logs, or PPU telemetry for an assigned Linux host. These are separate collection tasks.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [collect_kernel_headers_minimal.sh](collect_kernel_headers_minimal.sh) | Copies the minimal files needed from a kernel header/build tree. | `bash collect_kernel_headers_minimal.sh -i <kernel-build-dir> -o <output-dir>`. Use `--help` for architecture and other options. |
| [collect_system_logs.sh](collect_system_logs.sh) | Collects dmesg, messages, MCE and other system evidence. | `sudo bash collect_system_logs.sh [output-dir]`. Without an argument the destination is a dated directory in `/tmp`. |
| [collect_ppu_monitor.sh](collect_ppu_monitor.sh) | Starts parallel ppudbg telemetry streams for the configured PPU devices. | Set `DEVICES` and run `bash collect_ppu_monitor.sh` on a machine with `ppudbg`. Output streams are written under `ppu_stream_logs/` and Ctrl+C stops collection. |
