# CX6 resilient NIC stress

Runs a two-host CX6 physical, cross-card bond (modes 1/2/4/6), or RDMA write workload with a persistent evidence directory and recovery from transient management-channel outages via `lib/resilience.py`.

## Requirements and working directory

- Run on Linux with Bash and Python 3 (standard library only; `controller.py` imports Linux `fcntl`, including for `plan` mode).
- Target endpoints require SSH access (OpenSSH with ControlMaster reuse via `lib/transport.py`), `numactl`, `iproute2`, `ethtool`, `sysstat` (`sar`), `ipmitool`, `systemd` (`journalctl`), and the traffic tools required by the selected profile.
- Run from this directory so `controller.py` resolves `lib/` and default `--profile profiles/cx6_25g.json`.

## Commands and options

```bash
bash nic_stress.sh plan --profile profiles/cx6_25g.json --mode formal
bash nic_stress.sh precheck --profile profiles/cx6_25g.json
bash nic_stress.sh run --mode smoke --profile profiles/cx6_25g.json --case physical
bash nic_stress.sh status --run <run-dir>
bash nic_stress.sh resume --run <run-dir>
bash nic_stress.sh tune --profile profiles/cx6_25g.json
```

CLI options from `controller.py`:
- Positional `action`: `plan`, `precheck`, `run`, `status`, `resume`, `tune`
- `--profile`: profile JSON path (default `profiles/cx6_25g.json`)
- `--mode`: `smoke` or `formal` (default `smoke`)
- `--case`: repeatable filter (`physical`, `bond_mode1`, `bond_mode2`, `bond_mode4`, `bond_mode6`, `ib`)
- `--output`: controller output root (default `/dev/shm/nic_stress_suite/controller`)
- `--run`: run directory (required for `status` and `resume`)
- `--streams`: integer TCP stream override
- `--resume-token`: optional resume token override

## Execution flow

`nic_stress.sh` execs `python3 -u controller.py "$@"`. The controller acquires a non-blocking `flock` lock (`lock_path` in profile, default `/dev/shm/nic_stress_suite/target.lock`), validates host serials/MACs/BDFs via `remote_agent.py` over `lib/transport.py`, starts monitoring and traffic workers with leases covering `duration + 1800s`, polls via `lib/resilience.py` (logging transient outages to `control_outages.jsonl` without stopping local workers), collects two-end raw ZIPs with SHA256 verification, reviews kernel journal/ethtool/BMC SEL deltas, and restores temporary state.

Formal planned durations: `physical` 172800s (48h), `bond_mode1`/`2`/`4`/`6` 21600s (6h each), `ib` from `durations.ib_seconds`. Smoke duration comes from `smoke_seconds` (`30` in `cx6_25g.json`).

## Output

Under `<output>/<run_id>/`: `summary.json`, `summary.csv`, `completion.json`, per-case `control_outages.jsonl`, `cleanup.json`, `result.json`, `dut_raw.zip`, `peer_raw.zip`, and `*_transfer_manifest.json`. Exit `0` when all selected rows are `PASS`/`SMOKE_PASS`, `2` on gaps/errors, `130` on interrupt.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_stress.sh](nic_stress.sh) | Thin Bash launcher forwarding all arguments to `controller.py`. | Primary entry point from this directory. |
| [controller.py](controller.py) | Orchestrates plan/precheck/run/status/resume/tune and evidence collection. | Invoked via `nic_stress.sh`. |
| [remote_agent.py](remote_agent.py) | Dispatches `<module>.<fn>` JSON actions (`common`, `inventory`, `affinity`, `bonding`, `traffic`, `monitoring`, `tuning`) on the peer. | Invoked by `controller.py` alongside `lib/`. |

## Subdirectories

- [NIC stress support modules](lib/README.md)
- [CX6 pressure profiles](profiles/README.md)
- [CX6 resilience validation](validation/README.md)
