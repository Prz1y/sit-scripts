# Four-VD SSD performance

Use the SSD driver, the four-VD target JSON and the corresponding config. This recorded configuration selects one VD per RAID level and captures matching physical-member evidence.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_ssd4vd.sh](run_ssd4vd.sh) | Runs the four-VD campaign with the matching preparation and output paths. | From the original deployment layout supply a new case result directory. |
| [verify_ssd4vd_targets.py](verify_ssd4vd_targets.py) | Verifies the four test VDs and underlying SSD members. | Invoked by the runner with the verified target and workload configuration. |

## References

- [Original SSD deployment commands](../../README.md)
