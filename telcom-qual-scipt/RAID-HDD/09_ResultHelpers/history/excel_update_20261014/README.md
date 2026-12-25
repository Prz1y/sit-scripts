# excel update 20261014

Archived case material for RAID report and evidence helpers. Workbook, report, screenshot, file delivery and evidence verification for a recorded case.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

For result edits, work with the cited case workbook or report and confirm the destination before writing.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [0dd928416e_inspect_workbook.py](0dd928416e_inspect_workbook.py) | Reads or verifies the workbook evidence for this case. | Use Python with the saved case workbook and paths specified by the archived helper. |
| [72122fe41f_publish_preserved_workbook.py](72122fe41f_publish_preserved_workbook.py) | Builds or updates workbook records for this case. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [a08cb3267e_prepare_patch.py](a08cb3267e_prepare_patch.py) | Carries out the recorded preparation or transition for this case. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [ec33c8332e_update_workbook.mjs](ec33c8332e_update_workbook.mjs) | Builds or updates workbook records for this case. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
