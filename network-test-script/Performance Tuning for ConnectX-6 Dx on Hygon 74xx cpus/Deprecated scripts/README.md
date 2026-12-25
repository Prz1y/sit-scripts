# Earlier CX6 Dx tuning attempts

Historical tuning and diagnostic scripts superseded by `A_run.sh` and `B_run.sh` in the parent directory.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [network_diag.sh](network_diag.sh) | Read-only 15-section diagnostic report for 100G `mlx5_core` throughput (PCIe link, ASPM, IOMMU, CPU governor/C-states, mitigations, NUMA, sysctl, IRQ, RPS/RFS, RSS, iptables/conntrack). | `sudo bash network_diag.sh`. Note: contains bare-word variable declarations (e.g., `iommu_mode`, `freq`, `thp`) that fail under `set -euo pipefail` when those branches execute; treat as reference unless inspected first. |
| [network_tune_test_v1.sh](network_tune_test_v1.sh) | First archived auto-detect tuning and dual-port `iperf` runner (stops `irqbalance`, sets performance governor, sysctls, MTU 9000, ring 8192, `rx-usecs 128`, IRQ/XPS pinning, routes, firewall ports `5001`/`5002`). | `sudo bash network_tune_test_v1.sh [1\|2] [<server-ip>] [<duration>]` (or interactive menu; `AUTO_YES=1` skips connectivity confirmation). Logs to `/tmp/iperf_logs/<YYYYMMDD_HHMMSS>/`. Restarts `irqbalance` on exit. |
| [network_tune_test_v2.sh](network_tune_test_v2.sh) | Second archived variant: caps queues at 16, sets `rx-usecs 64`, disables `kernel.numa_balancing`, clears RPS/RFS, adds raw `NOTRACK` rules for ports `5001-5100`/`6001-6100`, and runs 3 `iperf` instances x 5 flows per port (ports `5001-5003`/`6001-6003`). | `sudo bash network_tune_test_v2.sh [1\|2] [<server-ip>] [<duration>]` (`AUTO_YES=1` supported). Logs to `/tmp/iperf_logs/<YYYYMMDD_HHMMSS>/`. Restores `irqbalance`, `kernel.numa_balancing=1`, and removes added `NOTRACK` rules on exit. |

Both `v1` and `v2` note that `softnet_stat` hex parsing uses GNU `awk`'s `strtonum()`, which returns `0` under Debian's default `mawk`.
