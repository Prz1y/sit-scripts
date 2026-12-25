# Twelve-SSD JBOD test

Use with the SSD driver and the assigned direct-pass device mapping. The wrapper expects the original deployment layout and an active_mapping.path pointing to the verified target JSON.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_ssd12.sh](run_ssd12.sh) | Runs the verified 12-SSD JBOD campaign and collects evidence. | From the original deployment layout pass the unique run directory as the sole argument. |
| [verify_ssd12_targets.py](verify_ssd12_targets.py) | Checks the case's 12 physical SSD identities and records readiness evidence. | Called by the runner with the matching config and active target mapping. |

## References

- [Original SSD deployment commands](../../README.md)
