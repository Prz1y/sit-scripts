# CX6 Ethernet settings

These configs select tuning and packet/stream combinations used during CX6 25GbE case work:

| Profile | Key differences from `../cx6_25g.conf` |
| --- | --- |
| [TCP_BI_1500_32.conf](TCP_BI_1500_32.conf) | `UDP_SIZES="2048 65507"`, `UDP_FANOUT=64`, `TCP_FANOUT=1`, `TCP_BI_STREAMS_BY_MTU=([1500]=32)`, `RX_STEERING_QUEUES=24`, separate IRQ (`24` CPUs/port) and app (`16` CPUs/port) pools. |
| [UDP_1500_2K_64.conf](UDP_1500_2K_64.conf) | `UDP_SIZES="2048 65507"`, `UDP_FANOUT=64`, `RX_STEERING_QUEUES=32`, no `TCP_FANOUT=1` or `TCP_BI_STREAMS_BY_MTU`, expanded app CPU pools (`24` CPUs/port) and `16`-CPU IRQ pools. |
| [UDP_BASE_32.conf](UDP_BASE_32.conf) | Full 6-size `UDP_SIZES` (`2048`–`65507`) with `UDP_FANOUT=32` (baseline 32-stream UDP profile). |

## How to use

Select a profile via `NIC_PERF_CONFIG` when invoking `../nic_perf_test_cx6.sh`, and verify the peer host, serial numbers, interface map, and CPU/NUMA assignments before starting.
