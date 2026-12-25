# Reboot cycles with encryption-card checks

Uses the Tianyi Cloud reboot controller with optional encryption-card tests. It configures tty auto-login and profile entries for restart recovery. The card drivers and /usr/local/bin/bench are target dependencies.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctyun_cycle_launch.sh](ctyun_cycle_launch.sh) | Configures and runs the selected reboot, DC or AC case and resumes after boot. | Review `bash ctyun_cycle_launch.sh --help` for `--power`, `--loop`, `--flag` and `--enccard`. Start with the case's required mode and loop count. |
| [ctyun_system_check.sh](ctyun_system_check.sh) | Takes and compares per-cycle machine, disk, network and PCIe checks. | Called by the cycle launcher with the matching stage and result directory. |
| [ctyun_system_info.sh](ctyun_system_info.sh) | Captures a machine hardware baseline. | Used by the cycle launcher and checks from the same edition. |
| [enccard_load.sh](enccard_load.sh) | Loads the encryption-card driver modules for an approved card test. | Use the installed kernel-matched modules with the card mode of the cycle launcher. |

## References

- [Original encryption-card package notes](README_%E8%AF%B4%E6%98%8E.txt)
