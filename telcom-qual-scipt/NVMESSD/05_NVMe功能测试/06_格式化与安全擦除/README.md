# R091 format and R116 secure erase

These case runners expect the original 6.4T project tree and resolve an assigned device by case settings. Both operations can destroy device data.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [R091_format_runner.py](R091_format_runner.py) | Runs the recorded R091 format mode and generates its evidence. | From the original project working directory pass `<device-index> <mode> <secure-erase-setting> <tag>` to the runner after verifying identity and configuration. |
| [R116_secure_erase_runner.py](R116_secure_erase_runner.py) | Runs the recorded R116 secure-erase mode and records the outcome. | From the original project working directory pass `<device-index> <mode> <secure-erase-setting> <tag>` with the case-supported values and exact test targets. |
