# IPMI power and sensors

These tools use `ipmitool`. Supply the applicable BMC identity and authentication in the accepted arguments or environment. Only the power-on tools issue chassis power commands.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [bmc_power_on.sh](bmc_power_on.sh) | Checks chassis power state and issues power-on if off. | `bash bmc_power_on.sh -H <bmc-host> [-U <user>] -P <pass> [--dryrun] [--watch [seconds]]` (or set `BMC_IP`, `BMC_USER`, `BMC_PASS`; defaults: `-U admin`, `--watch` `30` s). |
| [ipmi_periodic_poweron.sh](ipmi_periodic_poweron.sh) | Periodically requests IPMI chassis power-on. | `bash ipmi_periodic_poweron.sh -H <bmc-host> [-U <user>] [-P <pass>] [-I <iface>] [-t <seconds>] [--until-on]` (defaults: `-U Administrator`, `-I lanplus`, `-t 20`; `-h`/`--help` prints usage). |
| [ipmi_ac_guardian.py](ipmi_ac_guardian.py) | Peer-side AC power-cycle guardian with System GUID / serial verification, off-dwell waiting, `flock` single-instance locking, and JSONL event logging. | Supply `BMC_HOST` (or `--bmc`), `BMC_USER` (or `--user`), and required `IPMI_PASSWORD` via environment. Run `python3 ipmi_ac_guardian.py --bmc <bmc-host> --expected-guid <uuid> --check-only` first; defaults: `--cycles 200`, `--off-dwell 30`, `--poll 5`, `--retry-interval 30`, `--heartbeat 300`, `--idle-timeout 0`. Also supports `--config`, `--expected-serial`, `--guardian-serial`, `--log`, `--stop-file`, `--lock-file`, and `--no-lock`. |
| [getsensor_v1.2.sh](getsensor_v1.2.sh) | Streams IPMI temperature, power, and fan sensor data to `<prefix>.log` and `<prefix>.csv`. | On a host with local IPMI access run `bash getsensor_v1.2.sh [output-prefix]` (default: `sensor`). Stop with Ctrl+C. |
