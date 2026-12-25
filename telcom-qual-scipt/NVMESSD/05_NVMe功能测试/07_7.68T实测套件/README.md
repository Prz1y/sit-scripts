# 7.68 TB controller and result helpers

This is the recorded 7.68 TB execution workflow. It uses the original project tree and matches the drive identity by serial and PCI BDF. Some case actions change device power state, drivers, or storage contents.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [cases.py](cases.py) | Reuses the documented 6.4 TB case commands with live 7.68 TB target resolution. | Set the original project context, then select the desired supported action in the runner. |
| [remote.py](remote.py) | Transfers files and captures server-side command output for this case suite. | Used with the matching case controller and its assigned host/access settings. |
| [run_r087.sh](run_r087.sh) | Launches the recorded R087 power-cycle workflow (`r087_power_cycle_768.sh` with `RUN_TAG=formal`) and writes `result.json` via `cases.py`. | Review the target mapping and prepared test inputs before launching from the intended SUT case directory. |
| [r087_power_cycle_768.sh](r087_power_cycle_768.sh) | Cycles individual slots while running the approved mixed I/O pattern. | Used by `run_r087.sh` with the recorded wiring/identity match and selected `RUN_TAG`. |
| [run_driver.sh](run_driver.sh) | Launches `nvme_driver_unload_load_test.sh` (includes `#!/bin/bash` shebang) and verifies 10/10 unload/load rounds via `cases.py`. | Run on the approved host inside the recorded case working directory. |
| [nvme_driver_unload_load_test.sh](nvme_driver_unload_load_test.sh) | Exercises repeated NVMe driver unload/reload and collects evidence. | Use the configured approved host and output path. The driver changes affect visible NVMe devices. |
| [pull_results.py](pull_results.py) | Retrieves stored raw case results to the original project structure. | Run from the controller with the case project paths and host access configured. |
| [show_results.py](show_results.py) | Displays one recorded `result.json` by R-number. | From the package run `python3 show_results.py <case-number>` after bringing the corresponding result directory into the case layout. |
| [final_check.py](final_check.py) | Checks and summarizes the collected evidence for handoff, archives logs, then clears `dmesg`/SEL and truncates file-based system logs. | Use after pulling the case outputs into the original project layout. |

## Notes

- **System log fallback (`final_check.py`)**: Checks `/var/log/messages` first, then `/var/log/syslog` (copied to `messages_before_cleanup.log` and truncated). On journald-only systems, captures `journalctl --no-pager` as `journal_before_cleanup` without truncating journald.
