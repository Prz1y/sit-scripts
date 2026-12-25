# Standalone CX6 RDMA performance runner

`rdma_perf_test.sh` (version `1.0.2`) contains its configuration, execution engine, result parser, CSV writer, terminal PNG renderer, cleanup logic, and self-tests. It needs no external configuration file, Python package, or helper script. Run it with Bash on the DUT. The embedded engine uses Python 3.8+ standard-library modules.

Version `1.0.2` adds per-run peer-MAC verification after the prescribed ping; `topology_confirmed=True` is set for the recorded four-port same-name pairing, and each preparation still validates actual neighbor MACs against the opposite host's discovered NIC MAC before measured traffic starts.

The original RP1000 Ethernet runner remains unchanged at [nic_perf_test.sh](../../qualification/nic_qual_scripts/ethernet_perf/nic_perf_test.sh). Its phased two-host workflow informed this runner; its `txgbe`-specific tuning and parsers are not reused.

## Runtime requirements

Both hosts: root, Bash, Python 3.8+, six `perftest` commands (`ib_read_bw`, `ib_read_lat`, `ib_send_bw`, `ib_send_lat`, `ib_write_bw`, `ib_write_lat`), `numactl`, `iproute2` (`ip` and `ss`), `ethtool`, MFT `mst`, `systemctl`, coreutils `stdbuf`, `grep`, and `ping`. The DUT also needs OpenSSH client and optionally `sshpass` for password login. Use an existing SSH key or set `PEER_PASS` in the environment. No password is stored in the script, results, snapshots, or process-wrapper environment.

## Embedded configuration

Edit `CONFIG` and `PAIRS` near the top of `rdma_perf_test.sh` before running on another host pair. Key defaults in the script:

- `dut_management_ip`, `peer_host`, `peer_user='root'`, `ssh_port=22` (replace embedded defaults with `<dut-mgmt-ip>` / `<peer-mgmt-ip>` for another lab pair)
- `topology_confirmed=True` (set `False` until mapping and test window are confirmed for a new host pair)
- `nominal_gbps=25.0`, `duration_seconds=30`, `multi_uni_seconds=120`, `multi_bi_seconds=120`
- `cpus_per_port=4`, `qp_count=1`, `base_control_port=18515`, `ready_timeout=20`, `extra_timeout=90`, `all_sizes_timeout=600`
- `localcheck_gid_type='v1'`, `remote_root='/root/rdma_perf_runs'`
- `expected_pci_vendor='0x15b3'`, `expected_pci_device='0x101f'`
- `SIZES = [2**n for n in range(1, 26)]` (2 B through 33554432 B, 25 sizes)

Optional keys on each pair:

```python
'dut_cpus': '0-3', 'dut_mem': 0, 'dut_gid': 3,
'peer_cpus': '8-11', 'peer_mem': 0, 'peer_gid': 3,
```

Unspecified CPU and memory bindings are selected from the actual local NUMA node and allowed CPUs. Concurrent ports receive disjoint CPU sets. Unknown NUMA topology requires an explicit override. GID discovery requires a RoCE v2 entry whose IPv4-mapped address matches the configured test address. An explicit GID override must satisfy the same condition.

CPU affinity is checked with `sched_getaffinity`; the memory policy is checked with `numactl --show`. Each real command also prints inherited binding information.

## Commands

```bash
bash rdma_perf_test.sh plan > plan.json
bash rdma_perf_test.sh selftest
bash rdma_perf_test.sh precheck-local > precheck_local.json
bash rdma_perf_test.sh precheck > precheck_both.json
bash rdma_perf_test.sh localcheck --output <output-dir>
bash rdma_perf_test.sh smoke --output <output-dir>
bash rdma_perf_test.sh all --output <output-dir>
bash rdma_perf_test.sh ib_write_lat --output <output-dir>
bash rdma_perf_test.sh multi_bi --output <output-dir>
bash rdma_perf_test.sh resume <output-dir>/_runs/FORMAL_<timestamp>
```

`--output` defaults to `<script-dir>/results`. Single-case modes accept any key in `CASES`: `ib_send_bw`, `ib_send_lat`, `ib_read_lat`, `ib_write_lat`, `ib_read_bw`, `ib_write_bw`, `multi_uni`, `multi_bi`.

`plan` is offline and writes only stdout. `precheck-local` inventories only the DUT; `precheck` inventories both hosts. Neither changes IPs, MTUs, or services. Full runtime preflight additionally verifies bindings, identities, occupancy, and management-route protection before configuration changes.

`localcheck` uses real same-HCA loopback on the DUT (RoCE v1 by default, TCP control on `127.0.0.1`) without SSHing to the peer or changing addresses, MTUs, `firewalld`, MST, OFED, firmware, or IOMMU. All measurements are `DIAGNOSTIC_ONLY`.

`smoke` requires two hosts, prepares the real test interfaces, runs shortened samples, restores state, and keeps results diagnostic-only. For a formal run, use a persistent terminal such as `tmux`.

## Formal matrix and case interpretation

| Rows | Case | MTU | Acceptance |
| --- | --- | --- | --- |
| 91-101 | `ib_send_bw` | 1500, 9000 | Average >= 22.5 Gbit/s for sizes >= 65536 B |
| 102-110 | `ib_send_lat` | 9000 | `t_avg` < 5 us at 2, 4, 8, 16 B |
| 111-119 | `ib_read_lat` | 9000 | `t_avg` < 10 us at 2, 4, 8, 16 B |
| 120-128 | `ib_write_lat` | 9000 | `t_avg` < 5 us at 2, 4, 8, 16 B |
| 129-139 | `ib_read_bw` | 1500, 9000 | Average >= 22.5 Gbit/s for sizes >= 65536 B |
| 140-151 | `ib_write_bw` | 1500, 9000 | Average >= 22.5 Gbit/s for sizes >= 65536 B |
| 152-160 | `multi_uni` | 1500, 9000 | All ports concurrent; each >= 23 Gbit/s |
| 161-169 | `multi_bi` | 1500, 9000 | All ports concurrent; each total >= 46 Gbit/s |

The six single-port cases each retain a separate `-a` run and an explicit 25-size traversal from 2 B through 33554432 B, each for 30 seconds (`-a` is not combined with `-D`). A four-port full run has 952 server/client pairs (fixed-time groups total 27480 seconds / 7 h 38 min, excluding `-a`, setup, and connection overhead). Single-port cases run sequentially by port; only `multi_uni` and `multi_bi` run all ports concurrently.

R120-128 uses `ib_write_lat` to match the item name (despite copied `ib_send_lat` wording in the source workbook). `--report_gbits` means Gbit/s. The parser uses BW average, not peak. `multi_uni_seconds` defaults to `120`. Bidirectional output must contain total, Local, and Remote sections.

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

CSV files use UTF-8 with BOM for Excel. PNGs are generated from actual output using an embedded monospace font.

Formal setup adds only missing test IPv4 addresses (never flushes existing addresses), temporarily stops an active firewall, starts MST only if needed, and restores what it changed. Each endpoint process is owned by PID plus `/proc` start time (no global `pkill`). State journals remain on both hosts under `/root/rdma_perf_runs/<run_id>` for recovery.

Resume requires the identical script/configuration and device identities, verifies saved log hashes, and skips completed attempts (both passes and low results).

Exit codes: `0` completed; `1` completed with a numeric failure; `2` blocked, incomplete, interrupted, or execution/recovery error.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [rdma_perf_test.sh](rdma_perf_test.sh) | Standalone R91-R169 RDMA runner (embedded Python stdlib engine and config). | Edit `CONFIG`/`PAIRS` for the target host pair, then run the desired mode (`plan`, `selftest`, `precheck-local`, `precheck`, `localcheck`, `smoke`, `all`, single case, or `resume`). |
