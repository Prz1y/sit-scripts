# IPMI power and sensors

These tools use `ipmitool`. Supply the applicable BMC identity and authentication in the accepted arguments or environment. Only the power-on tools issue chassis power commands.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [bmc_power_on.sh](bmc_power_on.sh) | Checks state and issues power-on if the chassis is off. | `bash bmc_power_on.sh -H <bmc-host> -U <user> --dryrun` previews the power action. Use its documented credential option or BMC environment and add `--watch` for repeated checking. |
| [ipmi_periodic_poweron.sh](ipmi_periodic_poweron.sh) | Periodically requests IPMI chassis power-on. | `bash ipmi_periodic_poweron.sh -H <bmc-host> -U <user> --until-on` stops when the chassis reports on. `-t <seconds>` sets the interval. Supply authentication via the script's IPMI options or environment. |
| [ipmi_ac_guardian.py](ipmi_ac_guardian.py) | Peer-side AC power-cycle guardian with System GUID / serial verification, off-dwell waiting, `flock` single-instance locking, and JSONL event logging. | Pass `BMC_USER` and `IPMI_PASSWORD` via environment, verify target identity first with `python3 ipmi_ac_guardian.py --bmc <bmc-host> --expected-guid <uuid> --check-only`, then run with `--cycles 200 --off-dwell 30 --poll 5 --log <jsonl>`. |
| [getsensor_v1.2.sh](getsensor_v1.2.sh) | Streams IPMI temperature, power and fan sensor data to an output file. | On a host with local IPMI access run `bash getsensor_v1.2.sh [output-name]`. Stop the sampler with Ctrl+C. |
