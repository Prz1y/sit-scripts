# CX6 resilient NIC stress

Runs a two-host CX6 physical or bond workload with a persistent evidence directory and recovery from transient control failures. Run the controller and agent on Linux with Python 3 and Bash. The controller uses the Linux `fcntl` module, including for plan mode. Provide SSH access to the peer and the traffic tools required by the selected profile.

## How to use

From this folder use `bash nic_stress.sh plan --profile profiles/cx6_25g.json` to inspect the plan. Set the device/peer values in a case profile before using `precheck` and `run`. `--mode smoke` selects the shorter run and `status --run <run-dir>` reads recorded results.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_stress.sh](nic_stress.sh) | Passes the selected action and options to the local controller. | Run from this directory with the matching profile and action. |
| [controller.py](controller.py) | Plans the workload, coordinates the peer and records status/results. | Use the shell launcher with `plan`, `precheck`, `run`, `status`, `resume` or `tune` as required. |
| [remote_agent.py](remote_agent.py) | Handles targeted workload and evidence requests on the test peer. | The controller installs/invokes the matching agent. Keep it with the same lib directory. |

## Subdirectories

- [NIC stress support modules](lib/README.md)
- [CX6 pressure profiles](profiles/README.md)
- [CX6 resilience validation](validation/README.md)
