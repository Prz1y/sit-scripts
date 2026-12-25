# ConnectX-7 HCA on Hygon 74xx

Paired Linux scripts for dual-port ConnectX-7 `iperf` / `ib_write_bw` stress and six-tool RDMA `perftest` sweeps with NUMA binding. All scripts modify interface IPv4 addresses on the configured ports.

## Requirements and dependencies

- Linux test pair with root privileges, Bash, `iproute2`, `numactl`, `pciutils` (`lspci`), and RDMA `perftest` (`ibv_devinfo`, `ib_read_bw`, `ib_read_lat`, `ib_send_bw`, `ib_send_lat`, `ib_write_bw`, `ib_write_lat`).
- `HCA_iperf_stress.sh --env` installs missing `iperf`, `numactl`, `pciutils`, and `perftest` automatically via `apt-get`, `dnf`, or `yum` (attempting `epel-release` on `yum`).

## `HCA_iperf_stress.sh`

Edit `PORT1_DEV` and `PORT2_DEV` (and optionally `PORT1_IB`, `PORT2_IB`, IP addresses, `PORT1_TEST_PORT=5001`, `PORT2_TEST_PORT=5002`, `TEST_TIME=43200`, `IPERF_THREADS=3`) at the top of the script before running. Placeholder `PORT*_DEV` values fail validation immediately.

```bash
sudo bash HCA_iperf_stress.sh --env
sudo bash HCA_iperf_stress.sh --setup-ip server   # or: client
sudo bash HCA_iperf_stress.sh --iperf-server      # or: --iperf-client
sudo bash HCA_iperf_stress.sh --ib-server         # or: --ib-client
sudo bash HCA_iperf_stress.sh --kill
```

Options: `--env`, `--setup-ip <server|client>`, `--iperf-server`, `--iperf-client`, `--ib-server`, `--ib-client`, `--kill`, and `--app-numa <node>` (overrides automatic adjacent-NUMA selection derived from `lspci -vvv` with sysfs `numa_node` fallback).

- **System changes**: `--setup-ip` flushes existing addresses on `PORT1_DEV`/`PORT2_DEV`, assigns `/24` test IPs, and brings both links up. `--kill` runs `pkill -9 iperf` and `pkill -9 ib_write_bw`.
- **Output**: background `nohup` logs in the current working directory: `iperf_p1_server.log`, `iperf_p2_server.log`, `iperf_p1_client.log`, `iperf_p2_client.log`, `ib_p1_server.log`, `ib_p2_server.log`, `ib_p1_client.log`, and `ib_p2_client.log`.

## `rdma_server.sh` and `rdma_client.sh`

Edit `TEST_PORTS`, `NUMA_NODE` (default `"11"`), `ITERATIONS` (default `3`), `TIMEOUT_SEC` (server `300`, client `60`), `WAIT_BETWEEN_SEC` (default `5`), and client `MAX_RETRIES` (default `3`) before running. Both auto-discover RDMA HCA names via `ibv_devinfo` and `/sys/class/infiniband/<dev>/device/net`, add missing test IPs without flushing existing ones, and run `ib_read_bw`, `ib_read_lat`, `ib_send_bw`, `ib_send_lat`, `ib_write_bw`, and `ib_write_lat` with `--gid-index 3`.

```bash
# On peer (server) first
sudo bash rdma_server.sh

# On local host (client)
sudo bash rdma_client.sh
```

- **System changes**: adds missing `/24` IPv4 addresses on `TEST_PORTS`. `rdma_server.sh` also runs `pkill -f "^(ib_read|ib_send|ib_write)"` at startup.
- **Output**: `<script-dir>/rdma_results_<YYYYMMDD_HHMMSS>/<hostname>_{server,client}/` with per-device/IP subdirectories containing `<test>_run<N>.txt` and `_summary.txt` (note: the top-level `_summary.txt` is created empty; per-run PASS/TIMEOUT/FAIL lines are written to `<ip-dir>/_summary.txt`).

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [HCA_iperf_stress.sh](HCA_iperf_stress.sh) | Dual-port `iperf` and `ib_write_bw` launcher with automatic adjacent-NUMA placement. | Edit `PORT1_DEV`/`PORT2_DEV`, then run the desired action flags on both hosts. |
| [rdma_server.sh](rdma_server.sh) | Runs the six-tool `perftest` server suite on the configured ports. | Edit `TEST_PORTS` and `NUMA_NODE`, then `sudo bash rdma_server.sh` before starting the client. |
| [rdma_client.sh](rdma_client.sh) | Runs the matching six-tool `perftest` client suite with retry handling. | Edit `TEST_PORTS` and `NUMA_NODE`, then `sudo bash rdma_client.sh`. |
