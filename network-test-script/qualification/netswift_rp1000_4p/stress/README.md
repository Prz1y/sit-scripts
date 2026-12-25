# NIC stress suite

Reusable foreground two-host Linux runner for physical TCP ports, cross-card
bond modes 1/2/4/6, RDMA write stress, and opt-in IPv6 TCP qualification.
See [README_中文.md](README_中文.md)
for the Chinese workflow, topology, settings and result-file glossary.

## Package contents

- nic_stress.sh / controller.py: CLI and foreground orchestration.
- remote_agent.py / lib/: discovery, NUMA/IRQ validation, optional channel
  tuning, bonding, owned workers, monitoring, collection and restoration.
- profiles/cx6_25g.json: this lab's identities, port pairs, CPU/memory bindings,
  timings, stream counts, nominal-rate rule and explicit topology blocker.
- hardware_inventory.json: hardware reference; recheck before reuse.
- tests/: parser, verdict, safety and process-lifecycle self-check source.
- bin/iperf2 and vendor/: private x86-64 iperf2 binary and official source.
- VERSION / MANIFEST.sha256: version label and file-integrity manifest.

No credentials, run-state files, test results, intermediate logs or caches are
part of this tool archive. Keep runtime evidence outside the tool directory.

## Requirements

| Location | Dependency | Commands/purpose |
|---|---|---|
| Both hosts | Linux, Bash, Python 3.8+ | root, procfs/sysfs; Python standard library only, no pip dependencies |
| Both hosts | iproute2, ethtool | ip, interface/bond configuration and NIC statistics |
| Both hosts | numactl | CPU/memory binding and policy verification |
| Both hosts | sysstat | sar -n DEV 2 |
| Both hosts | util-linux, coreutils | taskset, stdbuf |
| IB case hosts | perftest | ib_write_bw with infinite run, GID and report_gbits support |
| IPv6 case hosts | iputils, MFT | ping -6 -M do; mlxlink -d BDF -c; ss is provided by iproute2 |
| IPv6 hosts with active firewalld | nftables | Scoped, owned IPv6 test-flow rules in the firewalld nftables backend |
| Both hosts | ipmitool | Read the configured local IPMI SEL |
| Both hosts | systemd | systemctl, journalctl |
| Hosts using firewalld | firewalld client | firewall-cmd for scoped temporary rules |
| DUT controller | OpenSSH client | ssh; peer SSH service must be available |
| Password authentication only | sshpass | sshpass -e with an environment-provided password |
| Persistent terminal | tmux | Keep the foreground controller and progress visible |
| Both hosts | iperf2 | Included private binary supports --sum-only and --txstart-time |

Use an SSH key or PEER_PASS in the environment; never place credentials in a
profile. The included binary is x86-64 and its dynamic dependencies must be
available (`ldd bin/iperf2`). For another architecture/OS, build the retained
vendor source on an idle compatible host and update iperf_binary. The kernel
must support bonding and the NIC's RDMA path. The suite does not install or
replace OFED, firmware or the kernel. Reserve sufficient RAM-backed result
space and collection capacity.

## Run in the current terminal

Synchronize the same package to both hosts, confirm the profile and test
window, then run inside the existing tmux window:

```bash
bash nic_stress.sh plan --mode formal --profile profiles/cx6_25g.json
bash nic_stress.sh precheck --profile profiles/cx6_25g.json
bash nic_stress.sh run --mode smoke --profile profiles/cx6_25g.json
bash nic_stress.sh run --mode formal --profile profiles/cx6_25g.json
```

The script stays in the foreground and does not create or detach tmux.
Use --case physical, bond_mode1, bond_mode2, bond_mode4, bond_mode6 or ib to
select a case. --streams overrides TCP concurrency. tune runs short candidate
trials. An interrupted continuous stress attempt is not stitched into a pass.

## Test definition

The opt-in `profiles/cx6_25g_ipv6.json` selects only `ipv6_tcp_uni` (workbook
rows 65-73): four concurrent ports, IPv6 TCP from peer to DUT, eight streams
per port, MTU 9000, maximum ring and pause RX/TX off. Smoke is 30 seconds;
formal load is 60 seconds with a 22.5 Gb/s reference threshold per 25G port.
IPv6 uses TCP socket autotuning by default (`ipv6.socket_window: "auto"`),
without a forced `-w`; an explicit per-case window is optional. The legacy
stress cases retain their required top-level socket window. No global sysctl
change is needed for this selection.
It uses iperf2 `-V` and explicit IPv6 source bindings, waits for DAD, checks
routes/NDP/jumbo ping and owned listeners, and restores the original port
settings and existing addresses. No IPv6 case is added to the legacy profile.

The IPv6 profile uses application CPU pools 16-19, 20-23, 160-163 and 164-167,
with NIC-local memory nodes 0, 0, 11 and 11. A live `workload_affinity.json`
records owned workload threads' actual allowed CPUs, running CPUs, CPU usage
and NUMA maps. Core placement is verified from the processes themselves.

With `ipv6.scoped_firewall: true`, temporary rules match the exact test input
interface, source/destination IPv6 pair and TCP server port. They bypass only
these test flows in firewalld's `filter_PREROUTING` and `filter_INPUT` chains,
including IPv6 reverse-path filtering. DUT rules match destination ports and
peer rules match server source ports. Rule ownership is recorded before writes
and only this run's uniquely marked rules are removed during restoration.
Other interfaces and firewall service/policy remain active. This opt-in mode
requires those chains in the firewalld nftables backend; legacy profiles do not
enable it. No global rpfilter setting is changed.

```bash
bash nic_stress.sh run --mode smoke --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh run --mode formal --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh restore --run /dev/shm/nic_stress_suite/controller/<run_id> --case ipv6_tcp_uni
```

CLI selection overrides profile `cases`, then falls back to the legacy plan.
The IPv6 profile does not schedule the long stress cases. Its evidence includes
per-port results, `case_steps.json`, mlxlink, ethtool, sar and both raw ZIPs.
Recovery requires saved state and refuses an active owned worker. Runtime
files under `/dev/shm` do not survive a reboot reliably.

Each smoke load lasts approximately 30 seconds, excluding preparation and
restoration. Formal durations are 6h per bond mode, 24h RDMA, 48h physical:
96 load hours for full coverage. Both bonds or all physical/RDMA ports run
concurrently within each case. Short cases precede long cases.

Reference bandwidth is summed nominal member bandwidth minus backup members;
minimum throughput is 90% of that reference. In the retained profile mode1
is 25G/22.5G minimum, and mode2/4/6 are 50G/45G minimum. The mode6 shared-L2
requirement is explicit; formal_blocked_cases prevents silently accepting an
unqualified topology. A blocked case remains a gap in full-suite completion.

-w 512k is a TCP socket-window/buffer parameter, not Ethernet packet length.
CPU/memory and optional IRQ pools are per-host/per-port. IRQ and channel
changes are disabled unless explicitly configured. Active irqbalance must
not override opted-in targeted IRQ settings. Storage workloads, storage IRQs
and global services are not modified.

## Evidence and integrity

DUT summaries: /dev/shm/nic_stress_suite/controller/<run_id>/
Two-end worker logs: /dev/shm/nic_stress_suite/runs/<run_id>/<case>/<role>/

Results include profile/hash snapshots, per-target JSON/CSV, interval logs,
sar, interface/driver counters, OS/BMC snapshots,
cleanup records, raw ZIPs and SHA-256 transfer manifests. These RAM-backed
files must be collected before reboot. Smoke never completes formal duration.
Missing evidence, interrupted jobs and incomplete case sets cannot pass.

Run self-checks on Linux:

```bash
python3 -m unittest discover -s tests -v
```

Upstream iperf2 source: https://sourceforge.net/projects/iperf2/files/iperf-2.2.1.tar.gz/
Source SHA-256: 754ab0a7e28033dbea81308ef424bc7df4d6e2fe31b60cc536b61b51fefbd8fb
Binary SHA-256: 83aded8f420db72bc47daacced650676b8006b8b154bcd6333fb9e70c7a5e078

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_stress.sh](nic_stress.sh) | Main shell entry to the reusable NIC stress controller. | Follow the existing guide for profile selection, supported cases and output. |
| [controller.py](controller.py) | Plans and runs the reusable NIC stress cases. | Called by nic_stress.sh. |
| [rp1000_controller.py](rp1000_controller.py) | Provides RP1000-specific overrides and evidence handling. | Use with an RP1000 profile and the matching agent when the case requires these overrides. |
| [remote_agent.py](remote_agent.py) | Runs the peer-side parts of the approved workload and evidence collection. | Launched by the selected controller and it uses the adjacent library. |

### Subdirectories

- [RP1000 multi-IP traffic helper](bin/README.md)
- [NIC stress support modules](lib/README.md)
- [RP1000 stress profiles](profiles/README.md)
