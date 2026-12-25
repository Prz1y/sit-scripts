# R054 firmware transitions under I/O

The retained SUT launcher alternates approved firmware while I/O runs on the configured SSDs. It uses barriers between rounds and requires the case's images and I/O tools.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [r054_fw_with_io_remote.sh](r054_fw_with_io_remote.sh) | Runs the R054 transition series and captures I/O and firmware evidence. | Configure the correct target list and image paths on the assigned SUT. The script distinguishes its `SMOKE` setting from the full run. |
