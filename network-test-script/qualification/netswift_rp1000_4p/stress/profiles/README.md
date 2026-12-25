# RP1000 stress profiles

All profiles define 10 GbE (`nominal_gbps: 10`, `minimum_ratio: 0.9`) RP1000 targets. Note: `controller.py`'s default `--profile` path (`profiles/cx6_25g.json`) does not exist here, so always pass `--profile profiles/<name>.json`.

| Profile | Cases | Ports | `smoke_seconds` | Notes |
| --- | --- | --- | --- | --- |
| [rp1000_10g.json](rp1000_10g.json) | `physical` | 2 | `30` | Standard 2-port RP1000 physical TCP stress. |
| [os_short_10g.json](os_short_10g.json) | `physical` | 2 | `10` | Short OS-only 2-port probe. |
| [short_power_10g.json](short_power_10g.json) | `physical` | 2 | `10` | Short power-measurement 2-port probe. |
| [rp1000_4p_bond.json](rp1000_4p_bond.json) | (default plan) | 4 | `30` | 4-port cross-card bonding stress (pass `--case bond_mode1`/`2`/`4`/`6` as needed). |
| [four_port_IPV6_4P_20261203.json](four_port_IPV6_4P_20261203.json) | `ipv6_tcp_uni` | 4 | `30` | 4-port IPv6 TCP (formal `60s`, MTU `9000`, `socket_window: "auto"`, `scoped_firewall: true`). |
| [four_port_IPV6_4P_20261203_0903.json](four_port_IPV6_4P_20261203_0903.json) | `ipv6_tcp_uni` | 4 | `30` | Timestamped variant of `four_port_IPV6_4P_20261203.json`. |
| [four_port_IPV6_4P_20261203_0904.json](four_port_IPV6_4P_20261203_0904.json) | `ipv6_tcp_uni` | 4 | `30` | Timestamped variant of `four_port_IPV6_4P_20261203.json`. |
| [four_port_IPV6_4P_20261203_0906.json](four_port_IPV6_4P_20261203_0906.json) | `ipv6_tcp_uni` | 4 | `30` | Timestamped variant of `four_port_IPV6_4P_20261203.json`. |
| [four_port_IPV6_4P_20261203_0910.json](four_port_IPV6_4P_20261203_0910.json) | `ipv6_tcp_uni` | 4 | `30` | Timestamped variant of `four_port_IPV6_4P_20261203.json`. |
| [four_port_IPV6_4P_20261203_FW_OFF.json](four_port_IPV6_4P_20261203_FW_OFF.json) | `ipv6_tcp_uni` | 4 | `30` | Same 4-port IPv6 layout with `scoped_firewall: false`. |

## How to use

From the stress suite root:

```bash
bash nic_stress.sh plan --profile profiles/<profile.json> --mode formal
```

Verify host serials, management IPs, MACs, BDFs, and `iperf_binary` inside the chosen JSON before running on a different host pair.
