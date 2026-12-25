# 20261022 BMC网页补证更新

Archived case material for RAID BMC and Redfish. BMC view, SEL/Redfish samples and case evidence for the selected RAID device.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [075dacb23d_finalize_status.py](075dacb23d_finalize_status.py) | Checks or captures evidence for BMC, SEL or Redfish. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [56326db352_verify.mjs](56326db352_verify.mjs) | Reads or verifies the workbook evidence for BMC, SEL or Redfish. | Use Node.js with the saved case workbook and paths specified by the archived helper. |
| [640577cd1c_update_records.py](640577cd1c_update_records.py) | Finalizes evidence or result metadata for BMC, SEL or Redfish. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [8600b9418e_prepare_apply.py](8600b9418e_prepare_apply.py) | Carries out the recorded preparation or transition for BMC, SEL or Redfish. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [9133de3ba7_update.mjs](9133de3ba7_update.mjs) | Builds or updates workbook records for BMC, SEL or Redfish. | Use Node.js from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [96153413eb_apply_preserving.py](96153413eb_apply_preserving.py) | Builds or updates workbook records for BMC, SEL or Redfish. | Use Python from the original project layout with the named result inputs. Verify the destination workbook before saving. |
| [f7ed331e3e_rebase_patch.py](f7ed331e3e_rebase_patch.py) | Recorded rebase patch helper for BMC, SEL or Redfish. | Inspect its arguments, paths and companion files in the original case before using Python. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
