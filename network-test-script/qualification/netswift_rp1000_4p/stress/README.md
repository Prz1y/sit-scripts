# RP1000 NIC stress suite

Foreground two-host Linux runner (version `0.2.3`, see [VERSION](VERSION)) adapted from the CX6 NIC stress framework for Net-Swift RP1000 10GbE (`txgbe`) physical TCP, cross-card bond modes `1`/`2`/`4`/`6`, IB/RDMA, and IPv6 TCP (`ipv6_tcp_uni`) qualification. See [README_中文.md](README_中文.md) for the Chinese guide and [WORKFLOW.md](WORKFLOW.md) for the step sequence.

## Package contents

- [nic_stress.sh](nic_stress.sh) -> [controller.py](controller.py): standard CLI entry point and foreground orchestration.
- [rp1000_controller.py](rp1000_controller.py): RP1000 wrapper over `controller.py` that maps `ipv6_tcp_uni` targets using `expected_ipv6_port_count`, excludes BMC SEL unavailability errors (OS-only review scope), and scans kernel journals for `txgbe` / `ens4f` / `ens21f` / `NETDEV WATCHDOG` errors.
- [remote_agent.py](remote_agent.py) and [lib/](lib/README.md): peer-side action dispatcher and support modules (includes `lib/ipv6.py`).
- [bin/multi_ip_iperf2.py](bin/README.md): multi-IP `iperf2` aggregator helper.
- [profiles/](profiles/README.md): 10 RP1000 physical, bond, short probe, and IPv6 JSON profiles.
- [VERSION](VERSION): suite version (`0.2.3`).

Note: unlike the upstream CX6 archive, this directory does **not** bundle `profiles/cx6_25g.json`, `profiles/cx6_25g_ipv6.json`, `bin/iperf2`, `vendor/`, `tests/`, `hardware_inventory.json`, or `MANIFEST.sha256`. Supply the external `iperf2` binary referenced by each profile's `iperf_binary` field (or update the profile path).

> **Default `--profile` caveat**: `controller.py` still defaults `--profile` to `profiles/cx6_25g.json`, which does not exist in this directory. Always pass `--profile profiles/<selected>.json` explicitly.

## Requirements

| Location | Dependency | Purpose |
| --- | --- | --- |
| Both hosts | Linux, Bash, Python 3.8+ | Root, procfs/sysfs, `fcntl`; Python standard library only. |
| Both hosts | `iproute2`, `ethtool`, `numactl`, `sysstat`, `util-linux`, `coreutils` | Interface/bond setup, `ss`, NIC stats, CPU/NUMA binding, `sar -n DEV 2`, `taskset`, `stdbuf`. |
| Both hosts | `iperf2` | External binary supporting `--sum-only` and `--txstart-time` (path set by profile `iperf_binary`). |
| Both hosts | `systemd` (`systemctl`, `journalctl`) | Service inspection and test-window kernel logs. |
| Optional / case-specific | `perftest` (`ib_write_bw`), `iputils` (`ping -6 -M do`), MFT (`mlxlink`), `nftables`, `firewall-cmd`, `ipmitool` | Needed for IB, IPv6, scoped firewalld rules, or BMC SEL collection when enabled. |
| DUT controller | OpenSSH client (`sshpass` only for password auth via `PEER_PASS`) | Two-host coordination without storing credentials in profiles. |

## Commands and options

Run from this directory inside an existing `tmux` session on the DUT:

```bash
# Standard controller via shell wrapper (always specify --profile)
bash nic_stress.sh plan --mode formal --profile profiles/rp1000_10g.json
bash nic_stress.sh precheck --profile profiles/rp1000_10g.json
bash nic_stress.sh run --mode smoke --profile profiles/rp1000_10g.json
bash nic_stress.sh run --mode formal --profile profiles/rp1000_10g.json
bash nic_stress.sh restore --run <run-dir> --profile profiles/rp1000_4p_bond.json --case ipv6_tcp_uni

# RP1000 OS-only / IPv6 wrapper (recommended for RP1000 IPv6 and OS-only runs)
python3 -u rp1000_controller.py plan --mode formal --profile profiles/four_port_IPV6_4P_20261203.json
python3 -u rp1000_controller.py run --mode smoke --profile profiles/four_port_IPV6_4P_20261203.json --case ipv6_tcp_uni
```

CLI options from `controller.py`:
- Positional `action`: `plan`, `precheck`, `run`, `status`, `resume`, `tune`, `restore`
- `--profile`: profile JSON path (**always pass explicitly**; script default `profiles/cx6_25g.json` is absent here)
- `--mode`: `smoke` or `formal` (default `smoke`)
- `--case`: repeatable filter (`bond_mode1`, `bond_mode2`, `bond_mode4`, `bond_mode6`, `ib`, `physical`, `ipv6_tcp_uni`)
- `--output`: controller output root (default `/dev/shm/nic_stress_suite/controller`)
- `--run`: run directory (required for `status`, `resume`, and `restore`)
- `--streams`: integer TCP stream override
- `--resume-token`: optional resume token override

Case selection order: CLI `--case`, then profile `cases`, then legacy plan order. Workbook row mapping in `CASE_ROWS`: `ipv6_tcp_uni` (`65-73`), `physical` (`170`), `bond_mode1` (`171-176`), `bond_mode2` (`177-182`), `bond_mode4` (`183-188`), `bond_mode6` (`189-194`), `ib` (`195`).

## Output and evidence

- Controller summaries: `/dev/shm/nic_stress_suite/controller/<run_id>/` (override with `--output`), including `manifest.json`, inventories, `summary.csv`/`summary.json`, `completion.json`, per-case `result.json`, `cleanup.json`, `dut_raw.zip`, `peer_raw.zip`, and `*_transfer_manifest.json`.
- Worker raw logs: `/dev/shm/nic_stress_suite/runs/<run_id>/<case>/{dut,peer}/`.
- `/dev/shm` is volatile; collect both directories before reboot.

## Subdirectories

- [RP1000 multi-IP traffic helper](bin/README.md)
- [NIC stress support modules](lib/README.md)
- [RP1000 stress profiles](profiles/README.md)
