# 20261020 host85 前置条件复测

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [138637fe50_patrol_prerequisites.sh](138637fe50_patrol_prerequisites.sh) | Recorded patrol prerequisites helper for patrol read. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [1397cd9604_audit.py](1397cd9604_audit.py) | Recorded audit helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [31633a906d_precheck.sh](31633a906d_precheck.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [408745d584_offline_state.sh](408745d584_offline_state.sh) | Recorded offline state helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [41610a5865_prepared_patrol.sh](41610a5865_prepared_patrol.sh) | Carries out the recorded preparation or transition for patrol read. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [42df470be1_prepare_jbod.sh](42df470be1_prepare_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [58bad01822_sel_precheck.sh](58bad01822_sel_precheck.sh) | Checks or captures evidence for BMC, SEL or Redfish. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [81cd14f900_final_restore.sh](81cd14f900_final_restore.sh) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [9158ae1174_erase_prerequisites.sh](9158ae1174_erase_prerequisites.sh) | Carries out the recorded preparation or transition for this case. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [99aaad0f7a_verify_handles.sh](99aaad0f7a_verify_handles.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a1088f60f3_online_state.sh](a1088f60f3_online_state.sh) | Recorded online state helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [b5c6ac3bc2_remote.py](b5c6ac3bc2_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [d4cce2d739_inspect_mapping.sh](d4cce2d739_inspect_mapping.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
