# 20261021 host176 bootdrive

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [21c020f5f3_precheck.sh](21c020f5f3_precheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [3244be9f9e_remote.py](3244be9f9e_remote.py) | Executes or controls the archived workflow for boot-drive selection. | Use the original controller and selected test host with the archived worker/configuration. |
| [5374e03861_set_vd.sh](5374e03861_set_vd.sh) | Recorded set vd helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [746fab9314_precheck.sh](746fab9314_precheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [86347cf6b3_postcheck.sh](86347cf6b3_postcheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [9f83cccd61_postcheck.sh](9f83cccd61_postcheck.sh) | Checks or captures evidence for boot-drive selection. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a2e44a05f7_set_vd.sh](a2e44a05f7_set_vd.sh) | Recorded set vd helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [a6dcc8cc96_set_pd.sh](a6dcc8cc96_set_pd.sh) | Recorded set pd helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [c3a3ff12b1_target.sh](c3a3ff12b1_target.sh) | Recorded target helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [ccd8043a0f_finalize.py](ccd8043a0f_finalize.py) | Finalizes evidence or result metadata for boot-drive selection. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [f357b4e2be_set_pd.sh](f357b4e2be_set_pd.sh) | Recorded set pd helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [fc37a19da0_target.sh](fc37a19da0_target.sh) | Recorded target helper for boot-drive selection. | Inspect its arguments, paths and companion files in the original case before using the case shell. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
