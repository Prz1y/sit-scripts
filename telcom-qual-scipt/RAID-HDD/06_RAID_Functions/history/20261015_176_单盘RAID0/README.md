# 20261015 176 单盘RAID0

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [0ff63b53a9_worker.sh](0ff63b53a9_worker.sh) | Executes or controls the archived workflow for drive and virtual-drive layout. | Use as the corresponding case stage with its original workload settings and companion files. |
| [2e4fa93635_deploy.py](2e4fa93635_deploy.py) | Recorded deploy helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [958f963aac_gate.py](958f963aac_gate.py) | Recorded gate helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [9996eff9a6_execute.sh](9996eff9a6_execute.sh) | Executes or controls the archived workflow for drive and virtual-drive layout. | Use as the corresponding case stage with its original workload settings and companion files. |
| [a106ae63b7_precheck.py](a106ae63b7_precheck.py) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [b5dcdae44e_start_check.py](b5dcdae44e_start_check.py) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [bae61cb14d_help.sh](bae61cb14d_help.sh) | Captures usage or version details for drive and virtual-drive layout. | Use when checking the original command interface against the archived case. |
| [c364599555_smoke.conf](c364599555_smoke.conf) | Archived settings or data for drive and virtual-drive layout. | Load alongside the original matching runner or use it to compare the recorded inputs. |
| [d8eb1b4a34_precheck.sh](d8eb1b4a34_precheck.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [eb9f89e127_launch.sh](eb9f89e127_launch.sh) | Builds or updates workbook records for drive and virtual-drive layout. | Use the case shell from the original project layout with the named result inputs. Verify the destination workbook before saving. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
