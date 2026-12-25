# 20261022 硬盘同版本FW六次刷新

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [02561ca69a_verify.mjs](02561ca69a_verify.mjs) | Reads or verifies the workbook evidence for firmware state. | Use Node.js with the saved case workbook and paths specified by the archived helper. |
| [0f9a12ffe6_fetch.py](0f9a12ffe6_fetch.py) | Transfers or preserves the captured evidence for firmware state. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [554a600428_prepare_resume.py](554a600428_prepare_resume.py) | Carries out the recorded preparation or transition for firmware state. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [5ae96c12d1_finish.py](5ae96c12d1_finish.py) | Recorded finish helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [6c9366b247_update.mjs](6c9366b247_update.mjs) | Builds or updates workbook records for firmware state. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [6e6a92956b_apply_preserving.py](6e6a92956b_apply_preserving.py) | Builds or updates workbook records for firmware state. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [9c2567880e_finalize.py](9c2567880e_finalize.py) | Finalizes evidence or result metadata for firmware state. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [d21ceba820_review.py](d21ceba820_review.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [e01fd05a90_prepare.py](e01fd05a90_prepare.py) | Carries out the recorded preparation or transition for firmware state. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [f8fb278df1_add_window_review.py](f8fb278df1_add_window_review.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
