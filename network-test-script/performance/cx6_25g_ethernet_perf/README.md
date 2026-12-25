# Hygon C86-7447N - ConnectX-6 Lx 25GbE Ethernet performance suite

This independent CX6 adapter preserves the original RP1000 baseline at [nic_perf_test.sh](../../qualification/nic_qual_scripts/ethernet_perf/nic_perf_test.sh). Runtime settings are loaded from [cx6_25g.conf](cx6_25g.conf) (override with `NIC_PERF_CONFIG`). Four physical ports run concurrently on both endpoints; application, receive, and IRQ roles have separate physical CPU cores and configurable NUMA memory policies.

## Dependencies

Both endpoints require root, Bash 4+, Python 3.8+ (standard library), `numactl`, `sysstat` (`sar`/`mpstat`), `iproute2` (`ip`/`ss`/`tc`), `ethtool`, `ipmitool`, `dmidecode`, `pciutils`, OpenSSH, `awk`/`grep`/`sed`/`find`, `tar`/`gzip`, coreutils, procps, and systemd utilities. The controller additionally requires `sshpass`. Use `tmux` for persistent foreground execution. Dependency error messages in `nic_perf_test_cx6.sh` provide `apt-get`, `dnf`, and `yum` install hints. Temporary `nft` rules require `nft`; hosts running `firewalld` also need `firewall-cmd`. Log collection reads `/var/log/messages` with fallback to `/var/log/syslog`. The kernel must support the selected IPvlan L2 or macvlan passthru type, network namespaces, `fq` qdiscs, and the configured `ntuple` RX steering rules.

Build the official unmodified netperf 2.7.0 source with `gcc` and `make`:

```bash
bash build_netperf.sh <netperf-2.7.0.tar.gz> <install-root>
```

The builder verifies the source SHA256 (`4569bafa4cca3d548eb96a486755af40bd9ceb6ab7c6abd81cc6aa4875007c4e`), builds `paced` (OMNI/histogram/interval/spin) and `classic` (same flags plus `--disable-omni`) variants with `-O2 -fcommon` (parallelism via `BUILD_JOBS`, default `4`), preserves build logs, and prints binary hashes. The regular `netserver` supports both OMNI and classic requests; `UDP_NETPERF_BIN_DIR` selects the UDP client variant.

## Run and acceptance

Deploy the tool and matching config at the same path on both hosts. In an existing `tmux` terminal on the controller:

```bash
cd <deploy-dir>
read -rsp 'Peer root password: ' SSHPASS; export SSHPASS; echo
bash ./nic_perf_test_cx6.sh auto
unset SSHPASS
```

Credentials are supplied only through `SSHPASS` (note: line 1 of `cx6_25g.conf` contains a stale comment mentioning `PEER_PASS`, while `nic_perf_test_cx6.sh` enforces `SSHPASS`).

Modes: `auto` (runs `smoke` then `all`, default if omitted), `smoke`, `dryrun` (alias for `smoke`), `all`, `tcp_uni`, `udp_uni`, `tcp_bi`, `udp_bi`, `latency`, `logcheck`, `failed`, and `probe` (uses `PROBE_PROTOCOL`, default `UDP_STREAM`, and `PROBE_MTU`, default `9000`). `NIC_PERF_CONFIG` selects an alternative profile. Formal STREAM samples remain 30 seconds for every size. TCP uses 32/64/128/256/512/1024/2048 KiB (`32768 65536 131072 262144 524288 1048576 2097152` B); UDP uses `2048 4096 8192 16384 32768 65507` B, preserving real IPv4 fragmentation. Both MTU 1500 and MTU 9000 and both directions are covered. `TCP_RR` uses 1-byte request/response at each MTU for 30 seconds (`RR_DURATION=30`; `3` in `smoke`/`dryrun`).

Each 25GbE port and required direction must meet 22500 Mbps (`NOMINAL_MBPS=25000`, `PASS_RATIO=90`) at the netperf receiver and in both endpoint `sar` windows. UDP additionally requires matching per-flow delivery counts, zero reported send errors, and successful worker exits. Raw samplings are retained; a fixed predeclared steady window (`MEASURE_WARMUP=2`, `MEASURE_TAIL=1`) includes every complete 2-second interval (`SAR_INTERVAL=2`), including low values. `sar` kB/s uses 1024 bytes. No latency threshold is invented; unavailable tool fields remain `NA`.

CPU/NUMA, IRQ, optional RPS, rings, socket/fragment settings, UDP pacing, distinct data ports, hardware RX steering, and isolated per-port namespaces are configurable. `TCP_FANOUT` also assigns TCP source aliases to deterministic hardware queues. `TCP_BI_STREAMS_BY_MTU` and `UDP_STREAMS_BY_SIZE` allow per-MTU or per-size concurrency settings. `QDISC_STRICT_UDP` applies actual-packet pacing; every protocol transition explicitly resets `fq` options. `UDP_TARGET_MBPS` is an upper tuning bound, independent of the 22500 Mbps acceptance threshold. `ISOLATE_PORT_NETNS` uses owned IPvlan L2 or macvlan passthru children (`PORT_NAMESPACE_LINK_TYPE`, default `ipvlan`) to separate fragment reassembly resources. Passthru preserves the physical MAC, and parent MAC/promiscuity are verified again after cleanup; physical NICs remain in the initial namespace for real `sar` and `ethtool` counters. Existing namespace names are rejected. Exit/signal cleanup uses the saved ownership/configuration manifest and records restoration readbacks.

Optional environment toggles in `nic_perf_test_cx6.sh`:
- `NIC_PERF_SKIP_SAMPLES` / `NIC_PERF_SKIP_CASES`: space-separated keys to reuse already completed full evidence (e.g. `UDP_BI:1500:2048` or `TCP_BI:9000`); skipped items emit no fabricated result rows.
- `ENABLE_CUSTOM_XPS=1`: invokes `tune_environment.py xps` on both endpoints with `CX6_TUNING_STATE_DIR=<script-dir>/environment`.
- `PROFILE_PERF=1`: records `perf` samples on `PERF_CPUS`.

## Output

Logs default to `/dev/shm/cx6_nic_perf/nic_perf_logs_<timestamp>` on both hosts (`LOG_ROOT` / `REMOTE_LOG_ROOT`). Copy both complete directories before reboot. `configuration/` contains the exact scripts, profile, and SHA256 hashes; `00_PREP/` contains before/applied/restored settings; phase/MTU/group folders retain each full command, log, exit code, timestamp, receiver/delivery counters, `sar`/`mpstat`, and window calculations; `11_LOGCHECK/` retains both endpoint NIC/OS/BMC evidence. Summary CSV files (`nic_perf_detail.csv`, `测试数据报告.csv`) supplement the raw logs.

See [README_CX6.md](README_CX6.md) for Chinese instructions and the four-link topology notes.

## Platform configuration notes

See [Hygon_7447N_ConnectX6_Lx_25GE_调优记录.md](../../../telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/docs/Hygon_7447N_ConnectX6_Lx_25GE_调优记录.md) for the platform topology, CPU/NUMA maps, measured tuning combinations, parsing fixes, and comparison with the supplied Hygon 74xx/CX6 Dx reference. [profiles/](profiles/README.md) retains purpose-specific configurations; some select only a subset of UDP sizes. Use `cx6_25g.conf` for the full configured matrix.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_perf_test_cx6.sh](nic_perf_test_cx6.sh) | Runs the CX6 Ethernet smoke, throughput, latency, probe, or log-only case. | `bash nic_perf_test_cx6.sh smoke` (or `auto`/`all`/phase mode) with `SSHPASS` set. |
| [build_netperf.sh](build_netperf.sh) | Builds the pinned netperf 2.7.0 `paced` and `classic` variants. | `bash build_netperf.sh <netperf-source.tar.gz> <install-root>`. |
| [cx6_stream_worker.py](cx6_stream_worker.py) | Helper subcommands: `run`, `namespace`, `sar`, `neighbours`, `qdisc`, and `steering`. | Invoked by `nic_perf_test_cx6.sh` for each phase. |
| [tune_environment.py](tune_environment.py) | Captures, applies, and restores NIC tuning (`snapshot`, `apply`, `restore`, `xps`; flags `--channels` default `16`, `--rx-usecs` default `-1`, `--cqe-compress` default `-1`; requires `CX6_TUNING_STATE_DIR`). | Invoked when `ENABLE_CUSTOM_XPS=1` or run manually on the assigned host. |
| [cx6_25g.conf](cx6_25g.conf) | Default full-matrix CX6 25GbE profile (update host IPs, serials, interfaces, and CPU/NUMA maps for other hosts). | Loaded automatically unless `NIC_PERF_CONFIG` overrides it. |

## Subdirectories

- [CX6 Ethernet settings](profiles/README.md)
