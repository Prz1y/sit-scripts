# Hygon C86-7447N - ConnectX-6 Lx 25GbE Ethernet performance suite

This independent CX6 adapter preserves the original RP1000 script as nic_perf_test.sh. Runtime settings are in cx6_25g.conf. Four physical ports run concurrently on both endpoints; application, receive and IRQ roles have separate physical CPU cores and configurable NUMA memory policies.

## Dependencies

Both endpoints require root, Bash4+, Python3.8+ (standard library), numactl, sysstat (sar/mpstat), iproute2 (ip/ss/tc), ethtool, ipmitool, dmidecode, pciutils, OpenSSH, awk/grep/sed/find, tar/gzip, coreutils, procps and systemd utilities. The controller additionally requires sshpass. Use tmux for persistent foreground execution. Temporary nft rules require nft; hosts running firewalld also need firewall-cmd. The kernel must support the selected IPvlan L2 or macvlan passthru type, network namespaces, fq qdiscs and the configured ntuple RX steering rules.

Build the official unmodified netperf2.7.0 source with gcc and make:

```bash
bash build_netperf.sh vendor/netperf-2.7.0.tar.gz /dev/shm/cx6_nic_perf_tools
```

The builder verifies the source SHA256, builds paced (OMNI/histogram/interval/spin) and classic (the same flags plus --disable-omni) variants, preserves build logs and prints binary hashes. The regular netserver supports both OMNI and classic requests; UDP_NETPERF_BIN_DIR selects the UDP client variant.

## Run and acceptance

Deploy the tool and matching config at the same path on both hosts. In an existing tmux terminal on the controller:

```bash
cd /dev/shm/cx6_nic_perf_tools
read -rsp 'Peer root password: ' SSHPASS; export SSHPASS; echo
bash ./nic_perf_test_cx6.sh auto
unset SSHPASS
```

Modes: auto (smoke then full matrix), smoke, all, tcp_uni, udp_uni, tcp_bi, udp_bi, latency, logcheck, failed and probe. NIC_PERF_CONFIG selects an alternative profile. Formal STREAM samples remain30seconds for every size. TCP uses32/64/128/256/512/1024/2048KiB; UDP uses2048/4096/8192/16384/32768/65507bytes, preserving real IPv4 fragmentation. Both MTU1500 and MTU9000 and both directions are covered. TCP_RR uses1byte request/response at each MTU for30seconds.

Each25GbE port and required direction must meet22500Mbps at the netperf receiver and in both endpoint sar windows. UDP additionally requires matching per-flow delivery counts, zero reported send errors and successful worker exits. Raw samplings are retained; a fixed predeclared steady window includes every complete2second interval, including low values. sar kB/s uses1024bytes. No latency threshold is invented; unavailable tool fields remain NA.

CPU/NUMA, IRQ, optional RPS, rings, socket/fragment settings, UDP pacing, distinct data ports, hardware RX steering and isolated per-port namespaces are configurable. TCP_FANOUT also assigns TCP source aliases to deterministic hardware queues. TCP_BI_STREAMS_BY_MTU and UDP_STREAMS_BY_SIZE allow per-MTU or per-size concurrency settings. QDISC_STRICT_UDP applies actual-packet pacing; every protocol transition explicitly resets fq options. UDP_TARGET_MBPS is an upper tuning bound, independent of the22500Mbps acceptance threshold. ISOLATE_PORT_NETNS uses owned IPvlan L2 or macvlan passthru children to separate fragment reassembly resources. PORT_NAMESPACE_LINK_TYPE selects the link type. Passthru preserves the physical MAC, and parent MAC/promiscuity are verified again after cleanup; physical NICs remain in the initial namespace for real sar and ethtool counters. Existing namespace names are rejected. Exit/signal cleanup uses the saved ownership/configuration manifest and records restoration readbacks. Credentials are supplied only through SSHPASS.

NIC_PERF_SKIP_SAMPLES can reuse a completed full sample such as UDP_BI:1500:2048. NIC_PERF_SKIP_CASES can reuse already completed case evidence (for example TCP_BI:9000). A skipped case produces no fabricated result; delivery coverage must be checked against the retained original evidence.

## Output

Logs default to /dev/shm/cx6_nic_perf/nic_perf_logs_<timestamp> on both hosts. Copy both complete directories before reboot. configuration/ contains the exact scripts, profile and hashes; 00_PREP/ contains before/applied/restored settings; phase/MTU/group folders retain each full command, log, exit code, timestamp, receiver/delivery counters, sar/mpstat and window calculations; 11_LOGCHECK/ retains both endpoint NIC/OS/BMC evidence. Summary CSV files supplement the raw logs. This archive contains only tool files, the retained configuration, documentation and vendor source; operational helpers and run artifacts belong in separate project folders.

See README_CX6.md for Chinese instructions and the four-link topology.

## Platform configuration notes

See docs/Hygon_7447N_ConnectX6_Lx_25GE_调优记录.md for the platform topology, CPU/NUMA maps, measured tuning combinations, parsing fixes and comparison with the supplied Hygon74xx/CX6Dx reference. profiles/ retains purpose-specific original configurations; some select only a subset of UDP sizes. Use the common cx6_25g.conf for the full configured matrix and consult the tuning record before reusing a profile on a different machine.

## Repository usage

### How to use

Prepare the local and peer 25 GbE links using the guide and configuration from this directory. The runner reads the selected profile and temporarily adjusts the assigned test interface settings.

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_perf_test_cx6.sh](nic_perf_test_cx6.sh) | Runs the CX6 Ethernet smoke, throughput, latency or log-only case. | Use `bash nic_perf_test_cx6.sh smoke` after configuration and peer preparation. The guide lists all modes and evidence locations. |
| [build_netperf.sh](build_netperf.sh) | Builds the pinned netperf source into its supported variants. | `bash build_netperf.sh <netperf-source.tar.gz> <install-root>` with the expected archive. |
| [cx6_stream_worker.py](cx6_stream_worker.py) | Starts and tallies the configured netperf streams and counter samples. | The shell launcher invokes this worker for each test phase. |
| [tune_environment.py](tune_environment.py) | Captures, applies and restores interface tuning settings. | Invoked for the phase by the performance launcher. Use its documented arguments only with the assigned interface. |

### Subdirectories

- [CX6 Ethernet settings](profiles/README.md)
