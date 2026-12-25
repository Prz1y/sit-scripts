# R059 and R064 hotplug reference

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_R059_R064_auto.sh](run_R059_R064_auto.sh) | Orchestrates the recorded automated slot/hotplug cases (`--batch-auto`) in a detached `tmux` session. | Run as root: `CTC_LOOPS=10 bash run_R059_R064_auto.sh` (`CTC_LOOPS` defaults to `10`; pass `-h`/`--help` for usage). |

## Notes

- **Required helper path mismatch**: `run_R059_R064_auto.sh` resolves `RUNNER="$SCRIPT_DIR/nvme_hotplug_unified_v2.sh"`, whereas that runner is stored at [`../../03_热插拔/nvme_hotplug_unified_v2.sh`](../../03_%E7%83%AD%E6%8F%92%E6%8B%94/nvme_hotplug_unified_v2.sh). Stage both scripts together (or symlink the runner beside the wrapper) before execution.
- **Dependencies**: Root privileges, `bash`, `nvme-cli`, `tmux`, and the four configured CTC 6.4 TB drive serial numbers present on the host.
- **Outputs**: Creates `Batch_Orchestration/<session>/` (`launch.txt`, `controller.log`, `run_status.txt`) beside the script; the main runner writes each case under `Test_Result_Batch_<timestamp>/`.
