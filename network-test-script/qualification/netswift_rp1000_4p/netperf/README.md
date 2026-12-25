# RP1000 four-port Ethernet performance

Two-host `netperf` performance runner adapted for Net-Swift RP1000 10GbE SFP+ (`txgbe`, PCI `8088:1001`).

## Dependencies and build

Both endpoints require root, Bash 4+, Python 3.8+ (standard library), `netperf`/`netserver` 2.7.0, `numactl`, `sysstat` (`sar`/`mpstat`), `iproute2` (`ip`/`ss`/`tc`), `ethtool`, `dmidecode`, `pciutils`, OpenSSH, `awk`/`grep`/`sed`/`find`, `tar`/`gzip`, and `nft`. The controller additionally requires `sshpass`. System log collection reads `/var/log/messages` with fallback to `/var/log/syslog`.

Build the unmodified `netperf` 2.7.0 `paced` and `classic` variants (`BUILD_JOBS` default `4`, checks expected source SHA256 `4569bafa4cca3d548eb96a486755af40bd9ceb6ab7c6abd81cc6aa4875007c4e`):

```bash
bash build_netperf.sh <netperf-2.7.0.tar.gz> <install-root>
```

## Configuration files

Set `NIC_PERF_CONFIG` to override the default [rp1000_4p.conf](rp1000_4p.conf). Update host IPs, serials, interface names, binary paths, and CPU/NUMA maps before running on another host pair.

| Config | Target | Ports | `NOMINAL_MBPS` / `PASS_RATIO` | `TEST_DURATION` / `SMOKE_DURATION` / `RR_DURATION` | Concurrency (`TCP` / `UDP_UNI` / `UDP_BI`) |
| --- | --- | --- | --- | --- | --- |
| [rp1000_4p.conf](rp1000_4p.conf) | 4-port RP1000 (`ens4f0:230`, `ens4f1:231`, `ens21f0:232`, `ens21f1:233`) | 4 | `10000` / `90` (9000 Mbps) | `30` / `10` / `30` | `8` / `24` / `36` |
| [rp1000_10g.conf](rp1000_10g.conf) | 2-port RP1000 (`ens21f0:230`, `ens21f1:231`) | 2 | `10000` / `90` (9000 Mbps) | `30` / `12` / `30` | `8` / `16` / `16` |

Both configs measure TCP sizes `32768 65536 131072 262144 524288 1048576 2097152` B and UDP sizes `2048 4096 8192 16384 32768 65507` B.

## Run

Deploy matching scripts and config to both hosts. Run from the deployment directory inside `tmux`:

```bash
read -rsp 'Peer root password: ' SSHPASS; export SSHPASS; echo
export NIC_PERF_CONFIG="$PWD/rp1000_4p.conf"
bash ./nic_perf_test_rp1000_4p.sh smoke
unset SSHPASS
```

Credentials are supplied only through `SSHPASS` (required).

Modes: `auto` (default if omitted; runs `smoke` then `all`), `smoke`, `all`, `probe`, `tcp_uni`, `udp_uni`, `tcp_bi`, `udp_bi`, `latency`, and `logcheck`. `smoke` shortens TCP to `32768` and UDP to `2048 65507` with `SMOKE_DURATION` and `RR_DURATION=3`. `NIC_PERF_SKIP_SAMPLES` and `NIC_PERF_SKIP_CASES` can reuse already completed evidence without fabricating new rows.

## Output

Results are written under `LOG_ROOT` / `REMOTE_LOG_ROOT` (configured in the `.conf` file) as `nic_perf_logs_<timestamp>/`, containing `configuration/` (copies of `nic_perf_test_rp1000_4p.sh`, `cx6_stream_worker.py`, active `.conf`, and hashes), `00_PREP/`, per-phase/MTU/group raw logs and `sar` windows, `11_LOGCHECK/`, `result_summary.log`, `nic_perf_detail.csv`, and `测试数据报告.csv`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_perf_test_rp1000_4p.sh](nic_perf_test_rp1000_4p.sh) | Runs the RP1000 Ethernet case matrix, tuning, monitoring, restoration, and report export. | `bash nic_perf_test_rp1000_4p.sh <mode>` with `SSHPASS` and `NIC_PERF_CONFIG`. |
| [build_netperf.sh](build_netperf.sh) | Builds the pinned netperf 2.7.0 `paced` and `classic` variants. | `bash build_netperf.sh <source.tar.gz> <install-root>`. |
| [cx6_stream_worker.py](cx6_stream_worker.py) | Shared worker handling `run`, `namespace`, `sar`, `neighbours`, `qdisc`, and `steering` subcommands. | Invoked by `nic_perf_test_rp1000_4p.sh`; keep alongside the runner. |
| [rp1000_4p.conf](rp1000_4p.conf) | Default 4-port RP1000 profile. | Loaded unless `NIC_PERF_CONFIG` overrides it. |
| [rp1000_10g.conf](rp1000_10g.conf) | 2-port RP1000 profile. | Select with `NIC_PERF_CONFIG="$PWD/rp1000_10g.conf"`. |
