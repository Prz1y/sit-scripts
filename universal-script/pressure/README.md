# Whole-server pressure

These Linux entries exercise CPU, memory and, where enabled, raw NVMe devices. They use the durations and target selection in their individual scripts.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ltp_stress_server.sh](ltp_stress_server.sh) | Drives CPU, memory, disk and networking loads using LTP and companion system tools. | Set `DURATION` and the test settings, then `sudo bash ltp_stress_server.sh`. The default is 24 hours and results are recorded in a dated `/tmp/ltp_stress_*` directory. |
| [stress-ng.sh](stress-ng.sh) | Repeatedly runs stress-ng memory and CPU pressure up to the configured total duration. | Set `DURATION` and `VM_PERCENT`, then `bash stress-ng.sh` with stress-ng installed. Inspect the generated `stress-ng_<timestamp>.log`. |
| [stress_fio_all.sh](stress_fio_all.sh) | Pairs host CPU/memory load with NVMe FIO pressure. | Use `sudo bash stress_fio_all.sh dryrun` to confirm the discovered targets, then `start`, `status` or `stop` as appropriate. Dates and logs are recorded beside the script. |
