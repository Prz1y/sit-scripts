# Recovered reboot-cycle source

This source snapshot contains the Tianyi Cloud reboot, DC and AC launcher with its matching check and information routines. Use its own option handling and configuration as one set.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctyun_cycle_launch.sh](ctyun_cycle_launch.sh) | Runs and resumes a selected stability cycle. | Review `bash ctyun_cycle_launch.sh --help` and supply the assigned power mode and loop count. It updates settings used to resume on boot. |
| [ctyun_system_check.sh](ctyun_system_check.sh) | Captures and compares system evidence for a cycle. | Invoked by the same directory's launcher. |
| [ctyun_system_info.sh](ctyun_system_info.sh) | Captures hardware and OS state. | Invoked with the launcher's matching working directory and case files. |
| [enccard_load.sh](enccard_load.sh) | Provides the card driver-loading step present in the recovered sources. | Use only for the corresponding card case and its installed driver modules. |
