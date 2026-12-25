# Standalone and supervised memory pressure

Choose the standalone case wrapper or the supervised `memory_pressure_linux` bundle. The two standalone wrappers save baselines and then clear `dmesg`, truncate `/var/log/{messages,syslog,kern.log}`, vacuum `journald`, and clear BMC SEL unless `CLEAR_SEL=0`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Memtester_Stress_Test_Linux_HE.sh](Memtester_Stress_Test_Linux_HE.sh) | Runs one `memtester` per CPU core (`nproc`) and captures load and diagnostics. | `sudo bash Memtester_Stress_Test_Linux_HE.sh <hours> [minutes]`. Defaults: `RESULT_DIR=./memtester_result_<ts>`, `SAMPLE_INTERVAL=120`, `RESERVE_MB=0` (auto 10%, min 1024), `CPU_THRESHOLD=90`, `MEM_THRESHOLD=90`, `CLEAR_SEL=1`, `ITERATIONS=1000000`. Optional `MEMTESTER_SRC`, `IPMITOOL`. |
| [Stressapptest_Stress_Test_Linux.sh](Stressapptest_Stress_Test_Linux.sh) | Runs sustained `stressapptest` memory pressure (`-i <cores> -C <cores> -W`) and records evidence. | `sudo bash Stressapptest_Stress_Test_Linux.sh <hours> [minutes]` (fractional hours allowed; total >= 60s). Defaults: `RESULT_DIR=./stressapptest_result_<ts>`, `SAMPLE_INTERVAL=60`, `MEM_PCT=94`, `CPU_THRESHOLD=90`, `MEM_THRESHOLD=90`, `CLEAR_SEL=1`. Optional `SAT_BIN`, `IPMITOOL`. |

> **Known script quirk**: Both standalone scripts save post-test `/var/log/{messages,syslog,kern.log}` as `logs_after/<name>.after.log`, but their grep loop looks for `messages_after_test.log`, `syslog_after_test.log`, and `kern_after_test.log`. Review `logs_after/*.after.log` manually before verdict.

## Subdirectories

- [Supervised Linux memory pressure](memory_pressure_linux/README.repository.md)

## References

- [Detailed pressure procedure and environment variables](../readme.md)
