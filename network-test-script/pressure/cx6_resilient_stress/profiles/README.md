# CX6 pressure profiles

Both profiles share the same CX6 25GbE host/port definitions (`name: CX6_Lx_25G_20261106`), differing only in smoke duration and control-channel retry interval:

| Profile | `smoke_seconds` | `control_retry_seconds` | Purpose |
| --- | --- | --- | --- |
| [cx6_25g.json](cx6_25g.json) | `30` | `10` | Standard two-host CX6 physical, bond (`mode1`/`2`/`4`/`6`), and IB stress profile. |
| [fault_validation.json](fault_validation.json) | `120` | `3` | Controlled status-channel outage validation profile (paired with `../validation/fault_control.py`). |

## How to use

From the parent directory, inspect a profile before running hardware checks:

```bash
bash nic_stress.sh plan --profile profiles/cx6_25g.json --mode formal
```
