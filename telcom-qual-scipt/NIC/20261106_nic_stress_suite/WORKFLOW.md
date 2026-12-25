# Workflow reference

Read README.md for requirements and commands, and README_中文.md for the
complete topology, configuration, matrix and result-file glossary.

The execution sequence is:

1. Lock targets and validate hardware identity and ownership.
2. Check existing workloads once, then capture NIC counters and OS/BMC baselines.
3. Validate CPU/memory placement; apply only configured target-local changes.
4. Prepare transient test ports/bonds, connectivity and scoped firewall rules.
5. Start two-end sar and owned traffic workers; synchronize TCP transmit start.
6. Keep the controller foreground, refresh leases and retain cumulative metrics.
7. Require the full duration and valid sample coverage; stop on invalid evidence.
8. Collect both ends and restore only this run's recorded changes.
9. Export mapped JSON/CSV results and transfer-integrity manifests.

Runtime data is separate from this source archive. A failed setup is a blocker,
smoke is diagnostic, and an interrupted continuous attempt does not pass.

The opt-in `ipv6_tcp_uni` case maps workbook rows 65-73. Use
`profiles/cx6_25g_ipv6.json` for four concurrent IPv6 TCP ports, MTU 9000,
eight streams per port, 30-second smoke and 60-second formal load. IPv6 setup
records ring/pause/MTU/address state before writes, waits for DAD, verifies
routes/NDP/jumbo ping, checks owned IPv6 listeners, and uses scoped runtime
firewall rules. Its finalizer collects mlxlink and ethtool evidence and restores
the recorded interface state. `restore --run RUN --case ipv6_tcp_uni` recovers
an inactive attempt with valid saved state; it never stops an active worker.

CLI case selection overrides profile `cases`; profiles without either retain
the legacy schedule. A selected-case completion is not a workbook-wide verdict.

With the IPv6 profile's scoped firewall mode, owned rules match only the test
interface, IPv6 endpoint pair and TCP server port in firewalld's prerouting and
input chains. This avoids reverse-path-filter interference without changing
global firewall service/settings. Both rules and runtime port changes are
restored. `workload_affinity.json` verifies live owned thread CPU masks and
records running CPUs, CPU usage and NUMA mappings during load.


