# Standalone CX6 RDMA performance runner

`rdma_perf_test.sh` contains its configuration, execution engine, result parser,
CSV writer, terminal PNG renderer, cleanup logic, and self-tests. It needs no
external configuration file, Python package, or helper script. Run it with Bash
on the DUT. The embedded engine uses Python 3.8+ standard-library modules.

Version 1.0.2 adds per-run peer-MAC verification after the prescribed ping.
On 2026-11-03 both physical hosts were made available by the user. Live chassis
identity, NIC identity, link rate, NUMA placement, routes, and occupancy were
checked. The embedded same-name four-port pairing is now confirmed and
`topology_confirmed=True`; each preparation still checks actual neighbor MACs
against the opposite host's discovered NIC MAC before measured traffic starts.
The two-host smoke run completed all 25 pairs and restored original network
and service state. Formal run details are in `双机执行_20261103/`.

Version 1.0.1 corrects aggregate CSV column selection: later Local/Remote fields
are retained, and unexpected fields raise an export error instead of being
silently dropped. Detail rows now identify the exact worksheet, server/client
execution rows, criterion row, and MTU/repeat rows. Summaries distinguish
diagnostic completion counts from formal matrix coverage. These are export and
traceability changes; no measurement command or acceptance threshold changed.
Eleven embedded self-tests passed on the target Linux host. The real loopback
execution evidence remains the v1.0.0 run described in the dated validation note.

`Excel对应核对_20261102/` contains a 79-row specification index and corrected
exports rebuilt from retained, hash-verified point records. Diagnostic data
does not complete formal Excel steps. Original exports are preserved in
`版本备份/` and the raw validation directory.

The original `以太网卡性能测试/nic_perf_test.sh` remains unchanged. Its phased
two-host workflow informed this runner; its txgbe-specific tuning and parsers
are not reused.

## Runtime requirements

Both hosts: root, Bash, Python 3.8+, six perftest commands, numactl, iproute2
(`ip` and `ss`), ethtool, MFT `mst`, systemctl, coreutils `stdbuf`, grep, and ping.
The DUT also needs OpenSSH client and optionally sshpass for password login.
Use an existing SSH key or set `PEER_PASS` in the environment. No password is
stored in the script, results, snapshots, or process-wrapper environment.

## Embedded configuration

Edit `CONFIG` and `PAIRS` near the top of the script. Defaults describe this
project's proposed `.193` DUT and `.134` peer, four CX6 Lx ports at 25 Gb/s.
The `192.168.230-233.*` addresses are temporary test addresses. Mapping was
verified on 2026-11-03. If reusing this file with another topology, set
`topology_confirmed=False` until mapping and the two-host window are confirmed.
Formal execution stops when the flag is false or per-run peer-MAC checks fail.

Optional keys on each pair:

```python
'dut_cpus': '0-3', 'dut_mem': 0, 'dut_gid': 3,
'peer_cpus': '8-11', 'peer_mem': 0, 'peer_gid': 3,
```

Unspecified CPU and memory bindings are selected from the actual local NUMA
node and allowed CPUs. Concurrent ports receive disjoint CPU sets. Unknown
NUMA topology requires an explicit override. GID discovery requires a RoCE v2
entry whose IPv4-mapped address matches the configured test address. An
explicit GID override must satisfy the same condition.

CPU affinity is checked with `sched_getaffinity`; the memory policy is checked
with `numactl --show`. `Mems_allowed_list` is a cpuset allowance, not the current
memory policy. Each real command also prints inherited binding information.

## Commands

```bash
bash rdma_perf_test.sh plan > plan.json
bash rdma_perf_test.sh selftest
bash rdma_perf_test.sh precheck-local > precheck_local.json
bash rdma_perf_test.sh precheck > precheck_both.json
bash rdma_perf_test.sh localcheck --output /root/cx6_rdma_local_validation
bash rdma_perf_test.sh smoke --output /root/cx6_rdma_smoke
bash rdma_perf_test.sh all --output /path/to/project/results
bash rdma_perf_test.sh ib_write_lat --output /path/to/project/results
bash rdma_perf_test.sh multi_bi --output /path/to/project/results
bash rdma_perf_test.sh resume /path/to/results/_runs/FORMAL_<timestamp>
```

`plan` is offline and writes only stdout. `precheck-local` inventories only the
DUT; `precheck` inventories both hosts. Neither changes IPs, MTUs or services.
Full runtime preflight additionally verifies bindings, identities, occupancy
and management-route protection before configuration changes.

`localcheck` uses real same-HCA loopback on the DUT. It does not SSH to the peer
or change addresses, MTUs, firewalld, MST, OFED, firmware, or IOMMU. The default
diagnostic transport is RoCE v1 because its link-local GID supports same-HCA
loopback without assigning test IPs on this host. The TCP control connection
uses `127.0.0.1`. Both RDMA endpoints use the same physical port and separate
CPU sets. Six tools run an `-a -n 100` sweep plus a 3-second sample; both
multi-port modes run all four local ports concurrently for 3 seconds. Only the
existing MTU is used. All measurements are `DIAGNOSTIC_ONLY` and can exceed
external link speed. They are not evidence of remote RoCE v2 connectivity,
physical link bandwidth, MTU9000 acceptance, or a formal case PASS.

`smoke` requires two hosts, prepares the real test interfaces, runs shortened
samples, restores state, and keeps results diagnostic-only. It does not replace
the formal matrix. For a formal run, use a persistent terminal such as tmux:

```bash
tmux new -s cx6_rdma
bash rdma_perf_test.sh all --output /path/to/project/results
```

## Formal matrix and case interpretation

| Rows | Case | MTU | Acceptance |
|---|---|---|---|
| 91-101 | ib_send_bw | 1500, 9000 | Average >=22.5 Gbit/s for sizes >=65536 B |
| 102-110 | ib_send_lat | 9000 | t_avg <5 us at 2,4,8,16 B |
| 111-119 | ib_read_lat | 9000 | t_avg <10 us at 2,4,8,16 B |
| 120-128 | ib_write_lat | 9000 | t_avg <5 us at 2,4,8,16 B |
| 129-139 | ib_read_bw | 1500, 9000 | Average >=22.5 Gbit/s for sizes >=65536 B |
| 140-151 | ib_write_bw | 1500, 9000 | Average >=22.5 Gbit/s for sizes >=65536 B |
| 152-160 | multi_uni | 1500, 9000 | All ports concurrent; each >=23 Gbit/s |
| 161-169 | multi_bi | 1500, 9000 | All ports concurrent; each total >=46 Gbit/s |

The six single-port cases each retain a separate `-a` run and an explicit
25-size traversal from 2 B through 33554432 B, each for 30 seconds. `-a` is not
combined with `-D`. A four-port full run has 952 server/client pairs. Fixed-time
groups total 27480 seconds (7 h 38 min), excluding `-a`, setup and connection
overhead. Single-port cases run sequentially by port; only the two multi-port
cases run all ports concurrently. Multi-port process overlap is recorded and
checked using client timestamps from the same physical host.

R120-128 contains copied `ib_send_lat` commands; this runner uses `ib_write_lat`
to match the item name. `--report_gbits` means Gbit/s, regardless of the stale
MB/sec wording in the case. The parser uses BW average, not peak. The
multi-unidirectional case leaves `$test_time` unspecified; 120 seconds is an
explicit configurable choice. Server/client duration arguments match.
No automatic QP tuning, IRQ rewrites, global sysctl tuning, sar or BMC capture
is added to these rows.

Both process exit codes and raw logs are required. Full size coverage is
validated against the client output. A unidirectional read/write listener can
print only the final `-a` size; this is not treated as a missing client matrix.
Latency listeners can print connection information without measurement rows.
Bidirectional output must contain total, Local, and Remote sections; the total
must agree with the two directional values within output precision/tolerance.
Sizes without numeric acceptance limits are `RECORDED`, not invented passes.
Missing values, unknown units, negative/nonfinite values, missing sizes,
duplicates, timeout or nonzero process exit are execution errors.

## Results and recovery

```text
<output>/
  _runs/<run_id>/
    manifest.json, script_snapshot.sh, console.log
    identity.json, resolved_bindings_<timestamp>.json
    matrix_<timestamp>.json, concurrency_<timestamp>.json
    summary.csv, results.csv, progress.json, completion.json
  <exact Chinese case name>/<run_id>/
    results.csv
    <point_id>/attempt_<timestamp>/
      server.log, client.log
      server_execution.json, client_execution.json, point.json
      <timestamp-only>.png
```

CSV files use UTF-8 with BOM for Excel. The eight-row summary includes
expected/completed counts and evidence paths. Detail rows include actual
interfaces, BDFs, RDMA devices/ports, GIDs, CPU/memory bindings, MTU, mode, byte
size, duration, averages, limits, verdict and both raw-log paths. Bidirectional
rows retain client-local and client-remote values as well as total. Fields not
printed by the tool, such as latency min/max in some duration modes, remain
blank. PNGs are generated from actual output using an embedded monospace font;
an excerpt is labelled and the full source log plus SHA-256 is identified.

Formal setup adds only missing test IPv4 addresses; it never flushes existing
addresses. It saves state before changes, temporarily stops an active firewall,
starts MST only if needed, and restores what it changed. It neither disables
services nor unconditionally starts services that were initially inactive.
Unexpected addresses and management interfaces are not deleted. CPU/memory
binding is per-process and requires no global restoration.

Each endpoint process is owned by PID plus /proc start time. Cleanup never
uses global pkill. Timeouts and TERM/INT are recorded, and only the owned child
process group is stopped. SIGKILL/power loss cannot run traps; state journals
remain on both hosts under `/root/rdma_perf_runs/<run_id>` for recovery.

Resume requires the identical script/configuration and device identities,
verifies saved log hashes, and skips completed low results as well as passes.
It does not cherry-pick a better sample. A partially completed concurrent group
requires a new run rather than combining separate executions. A missing
concurrency proof blocks reuse. Raw attempt logs are never overwritten.

Exit 0 means execution completed; 1 means completed with a numeric failure;
2 means blocked, incomplete, interrupted, or an execution/recovery error.
Read `completion.json` and `summary.csv` together. Formal verdicts remain the
user's decision. The runner does not edit the original Excel workbook.

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [rdma_perf_test.sh](rdma_perf_test.sh) | Runs the standalone R91–R169 RDMA test modes and evidence aggregation. | Follow the provided README for the embedded configuration, mode selection and review path. Prepare the RDMA tools and paired host ports before using the workload modes. |
