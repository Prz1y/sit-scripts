# Twelve independent RAID0 SSDs

Use the SSD performance driver with the approved configuration and mapping for 12 independent single-drive RAID0 VDs.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_ssd12raid0.sh](run_ssd12raid0.sh) | Carries out the approved 12-VD performance and preconditioning campaign. | From the original deployment layout supply a unique result directory after preparing and checking the targets. |
| [verify_ssd12raid0_targets.py](verify_ssd12raid0_targets.py) | Validates each single-drive VD and records per-member evidence. | Called by the case runner with the matching configuration and target JSON. |

## References

- [Original SSD deployment commands](../../README.md)
