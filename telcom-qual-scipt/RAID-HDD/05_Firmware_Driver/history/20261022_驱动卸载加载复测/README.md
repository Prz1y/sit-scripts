# 20261022 驱动卸载加载复测

Archived case material for RAID firmware and driver. Firmware refresh, driver reload and their before/after verification and capture.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [3f5e5b7502_fix_precheck.py](3f5e5b7502_fix_precheck.py) | Checks or captures evidence for driver state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [54fff69e52_fix_snapshot.py](54fff69e52_fix_snapshot.py) | Checks or captures evidence for driver state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [5b006f443b_fetch.py](5b006f443b_fetch.py) | Transfers or preserves the captured evidence for driver state. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [86655a9056_prepare.py](86655a9056_prepare.py) | Carries out the recorded preparation or transition for driver state. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [9b6b71fc00_record.py](9b6b71fc00_record.py) | Finalizes evidence or result metadata for driver state. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [b8375ac5c6_update.mjs](b8375ac5c6_update.mjs) | Builds or updates workbook records for driver state. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [bff7e55311_finish.py](bff7e55311_finish.py) | Recorded finish helper for driver state. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [c6a90d1bdb_review.py](c6a90d1bdb_review.py) | Checks or captures evidence for driver state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [c9cfc05e0c_finalize_record.py](c9cfc05e0c_finalize_record.py) | Finalizes evidence or result metadata for driver state. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [cf60db3d32_apply_preserving.py](cf60db3d32_apply_preserving.py) | Builds or updates workbook records for driver state. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [f6f432c706_verify.mjs](f6f432c706_verify.mjs) | Reads or verifies the workbook evidence for driver state. | Use Node.js with the saved case workbook and paths specified by the archived helper. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
