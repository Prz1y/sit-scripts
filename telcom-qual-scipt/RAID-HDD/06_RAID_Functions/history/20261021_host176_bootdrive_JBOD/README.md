# 20261021 host176 bootdrive JBOD

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [09b37f62a1_postcheck.sh](09b37f62a1_postcheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [0d6c7928ac_prepare_jbod.sh](0d6c7928ac_prepare_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [1c2c48a776_prepare_jbod.sh](1c2c48a776_prepare_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [27d3d71c88_set_bootdrive.sh](27d3d71c88_set_bootdrive.sh) | Recorded set bootdrive helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [39e82393c3_precheck.sh](39e82393c3_precheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [4f4a33a2e1_set_bootdrive.sh](4f4a33a2e1_set_bootdrive.sh) | Recorded set bootdrive helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [907bcf4496_postcheck.sh](907bcf4496_postcheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [bd482608c2_remote.py](bd482608c2_remote.py) | Executes or controls the archived workflow for boot-drive selection. | Use the original controller and selected test host with the archived worker/configuration. |
| [c621d5df3a_finalize.py](c621d5df3a_finalize.py) | Finalizes evidence or result metadata for boot-drive selection. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [f359724c2d_precheck.sh](f359724c2d_precheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [fb936caacd_poll_boot.py](fb936caacd_poll_boot.py) | Recorded poll boot helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using Python. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
