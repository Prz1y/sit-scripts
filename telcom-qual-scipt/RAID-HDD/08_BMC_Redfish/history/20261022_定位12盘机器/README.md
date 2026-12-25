# 20261022 定位12盘机器

Archived case material for RAID BMC and Redfish. BMC view, SEL/Redfish samples and case evidence for the selected RAID device.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [6b7f337bcc_bmc_health_ro.py](6b7f337bcc_bmc_health_ro.py) | Recorded bmc health ro helper for BMC, SEL or Redfish. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [95fa8385b7_bmc_storage_ro.py](95fa8385b7_bmc_storage_ro.py) | Recorded bmc storage ro helper for BMC, SEL or Redfish. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [b6bc0bd038_bmc_power_state_ro.py](b6bc0bd038_bmc_power_state_ro.py) | Carries out the recorded preparation or transition for BMC, SEL or Redfish. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
