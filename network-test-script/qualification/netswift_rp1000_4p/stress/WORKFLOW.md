# Workflow reference

Read [README.md](README.md) for requirements, actual package contents, and commands, and [README_中文.md](README_中文.md) for the Chinese guide.

Execution sequence:

1. Lock targets (`flock` on `lock_path`) and validate hardware identity and ownership.
2. Check existing workloads once, then capture NIC counters and OS (plus BMC when enabled) baselines.
3. Validate CPU/memory placement; apply only configured target-local changes.
4. Prepare transient test ports/bonds, connectivity, and scoped firewall rules.
5. Start two-end `sar` and owned traffic workers; synchronize TCP transmit start.
6. Keep the controller in the foreground, refresh leases, and retain cumulative metrics.
7. Require the full duration and valid sample coverage; stop on invalid evidence.
8. Collect both ends' raw ZIPs and restore only this run's recorded changes.
9. Export mapped JSON/CSV results and transfer-integrity manifests.

Use `rp1000_controller.py` for RP1000 OS-only or `ipv6_tcp_uni` runs (it maps IPv6 target addresses, excludes missing BMC SEL errors from blocking review, and scans kernel journals for `txgbe`, `ens4f`, `ens21f`, and `NETDEV WATCHDOG` errors).

Always pass `--profile profiles/<selected>.json` explicitly; `controller.py`'s default `profiles/cx6_25g.json` is not present in this directory. Select `ipv6_tcp_uni` with one of the `profiles/four_port_IPV6_4P_20261203*.json` profiles (`_FW_OFF` sets `scoped_firewall: false`).

`restore --run <run-dir> --profile <profile.json> --case ipv6_tcp_uni` recovers an inactive attempt with valid saved state; it never stops an active worker.

CLI `--case` overrides profile `cases`; profiles without either fall back to the legacy schedule.
