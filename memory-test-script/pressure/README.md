# Standalone and supervised memory pressure

Choose the standalone case wrapper or the supervised memory_pressure_linux bundle. The two standalone wrappers can archive and clear logs as part of the case, including SEL if enabled.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Memtester_Stress_Test_Linux_HE.sh](Memtester_Stress_Test_Linux_HE.sh) | Applies repeated memtester memory pressure and captures load and diagnostics. | `sudo bash Memtester_Stress_Test_Linux_HE.sh <hours> [minutes]`. Use `CLEAR_SEL=0` when the case retains BMC SEL. |
| [Stressapptest_Stress_Test_Linux.sh](Stressapptest_Stress_Test_Linux.sh) | Applies sustained stressapptest memory pressure and records evidence. | `sudo bash Stressapptest_Stress_Test_Linux.sh <hours> [minutes]`. Set `SAT_BIN` to an approved installed executable when needed. |

## Subdirectories

- [Supervised Linux memory pressure](memory_pressure_linux/README.repository.md)

## References

- [Detailed pressure procedure and environment variables](../readme.md)
