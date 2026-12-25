# Tianyi Cloud v1.8 on aarch64

Use these ELF programs on aarch64 Linux. Set executable permissions and invoke them directly from their deployed directory. The cycle launcher issues the selected reboot or power action.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ctyun_cycle_launch.sh](ctyun_cycle_launch.sh) | Vendor reboot/DC/AC controller. | Directly use `./ctyun_cycle_launch.sh --help` for the supported case options. |
| [ctyun_system_check.sh](ctyun_system_check.sh) | Vendor per-cycle system and disk check. | Called by the cycle launcher from the same architecture directory. |
| [ctyun_system_info.sh](ctyun_system_info.sh) | Vendor hardware inventory collector. | Called by the cycle launcher and related checks. |

## References

- [Original stability-case command and prerequisites](../../README.md)
