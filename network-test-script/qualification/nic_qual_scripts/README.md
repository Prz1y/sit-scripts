# Tianyi Cloud NIC functional qualification

Use the subdirectories for firmware/driver, Ethernet performance, physical port pressure, bonding, and Redfish inventory. The root scripts provide a standalone cable plug/unplug ping monitor and a NIC tuning helper.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [cable_plug_test.sh](cable_plug_test.sh) | Monitors ICMP reachability during physical cable unplug/replug cycles (`ROUNDS=20`, `POLL_INTERVAL=0.5s`) and logs DOWN/UP events to `/root/cable_test_results.txt`. | Override `SRC` and `TARGET` env vars for the assigned port pair, then `sudo -E bash cable_plug_test.sh` and follow the prompts (waits for final replug if exiting while DOWN). |
| [tune_net.sh](tune_net.sh) | Applies qualification network sysctls (`rmem_max`/`wmem_max=67108864`, `rmem_default`/`wmem_default=4194304`, `busy_poll=50`, `busy_read=50`, etc.) and NIC settings (ring `8192`, GRO/TSO/GSO on, coalesce `64us`/`64frames`). | `sudo bash tune_net.sh [iface ...]` (defaults to `ens4f0 ens4f1 ens5f0 ens5f1 ens6f0 ens6f1` if omitted). Modifies live host/interface settings. |

## Subdirectories

- [NIC bonding functional cases](bonding_test/README.md)
- [NIC qualification throughput and latency](ethernet_perf/README.md)
- [NIC firmware and driver qualification](fw_upgrade_control/README.md)
- [10 GbE physical port pressure](port_stress/README.md)
- [Redfish NIC inventory](redfish_query/README.md)
