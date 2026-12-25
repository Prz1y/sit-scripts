# 20261015 host85 第9项补测

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [298f2c5735_prepare_jbod.sh](298f2c5735_prepare_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [5c7d3a1ccd_remote.py](5c7d3a1ccd_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [7cce54140b_precheck.sh](7cce54140b_precheck.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [97f5163b85_parallel_locate.sh](97f5163b85_parallel_locate.sh) | Recorded parallel locate helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [ceaccfd83a_restore_20261016.sh](ceaccfd83a_restore_20261016.sh) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [dd7c348348_resume_check_20261016.sh](dd7c348348_resume_check_20261016.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
