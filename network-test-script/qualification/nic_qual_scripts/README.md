# Tianyi Cloud NIC functional qualification

Use the subdirectories for firmware, Ethernet performance, physical pressure, bonding and Redfish. The root scripts are the separate cable test and tuning helper.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [cable_plug_test.sh](cable_plug_test.sh) | Records link-down/link-up events during the cable insertion/removal cycles. | Configure the assigned port, then run `sudo bash cable_plug_test.sh` and follow the physical prompts. |
| [tune_net.sh](tune_net.sh) | Applies the qualification suite's NIC tuning to selected interfaces. | `sudo bash tune_net.sh <interface> [interface ...]` on the test host. This changes interface and system settings. |

## Subdirectories

- [NIC bonding functional cases](bonding_test/README.md)
- [NIC qualification throughput and latency](ethernet_perf/README.md)
- [NIC firmware and driver qualification](fw_upgrade_control/README.md)
- [10 GbE physical port pressure](port_stress/README.md)
- [Redfish NIC inventory](redfish_query/README.md)
