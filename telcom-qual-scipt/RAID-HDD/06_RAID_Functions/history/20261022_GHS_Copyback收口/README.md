# 20261022 GHS Copyback收口

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [2e7e883c46_apply_preserving.py](2e7e883c46_apply_preserving.py) | Builds or updates workbook records for copyback. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [3e74ea3b3b_prepare_build.py](3e74ea3b3b_prepare_build.py) | Carries out the recorded preparation or transition for copyback. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [7562f0a60a_update_records.py](7562f0a60a_update_records.py) | Finalizes evidence or result metadata for copyback. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [c6f895366c_finalize.py](c6f895366c_finalize.py) | Finalizes evidence or result metadata for copyback. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [d6571f6169_verify.mjs](d6571f6169_verify.mjs) | Reads or verifies the workbook evidence for copyback. | Use Node.js with the saved case workbook and paths specified by the archived helper. |
| [e732acfa60_update.mjs](e732acfa60_update.mjs) | Builds or updates workbook records for copyback. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
