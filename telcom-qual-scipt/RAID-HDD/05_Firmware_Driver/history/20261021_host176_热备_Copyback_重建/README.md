# 20261021 host176 热备 Copyback 重建

Archived case material for RAID firmware and driver. Firmware refresh, driver reload and their before/after verification and capture.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [2ddea42d43_driver_reload_20261022.sh](2ddea42d43_driver_reload_20261022.sh) | Carries out the recorded preparation or transition for driver state. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [424ce2e118_driver_retest_precheck.sh](424ce2e118_driver_retest_precheck.sh) | Checks or captures evidence for driver state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [99e873b139_driver_inspect.sh](99e873b139_driver_inspect.sh) | Checks or captures evidence for driver state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [b7bb6797af_driver_inspect_run1.sh](b7bb6797af_driver_inspect_run1.sh) | Checks or captures evidence for driver state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [fe05da1842_disk_fw_same_20261022.sh](fe05da1842_disk_fw_same_20261022.sh) | Recorded disk fw same 20261022 helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
