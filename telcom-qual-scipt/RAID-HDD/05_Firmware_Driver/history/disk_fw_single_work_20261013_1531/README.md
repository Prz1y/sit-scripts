# disk fw single work 20261013 1531

Archived case material for RAID firmware and driver. Firmware refresh, driver reload and their before/after verification and capture.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [016bbe6a0e_disk_fw_transition.sh](016bbe6a0e_disk_fw_transition.sh) | Recorded disk fw transition helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [047fef7b73_run_disk_fw_six.sh](047fef7b73_run_disk_fw_six.sh) | Executes or controls the archived workflow for firmware state. | Use as the corresponding case stage with its original workload settings and companion files. |
| [08fe79e4e6_prepare_vendor954_jbod.sh](08fe79e4e6_prepare_vendor954_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [0f4629944c_inspect_vendor_extraction_ro.sh](0f4629944c_inspect_vendor_extraction_ro.sh) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [1014416cce_post_rejected_download_ro.sh](1014416cce_post_rejected_download_ro.sh) | Transfers or preserves the captured evidence for firmware state. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [1a16d29a7d_remote_execute_hdparm.py](1a16d29a7d_remote_execute_hdparm.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [1a28b2a678_jbod_download_small_chunk.sh](1a28b2a678_jbod_download_small_chunk.sh) | Transfers or preserves the captured evidence for drive and virtual-drive layout. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [1b424d363a_disk_fw_transition.sh](1b424d363a_disk_fw_transition.sh) | Recorded disk fw transition helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [2d9a329be9_prepare_single_jbod.sh](2d9a329be9_prepare_single_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [34f985bcbd_probe_single_disk_ro.sh](34f985bcbd_probe_single_disk_ro.sh) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [375f9caaa0_disk_fw_vendor954_transition.sh](375f9caaa0_disk_fw_vendor954_transition.sh) | Recorded disk fw vendor954 transition helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [3aedbd77a1_disk_fw_transition.sh](3aedbd77a1_disk_fw_transition.sh) | Recorded disk fw transition helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [3fda54ad27_disk_fw_hdparm_transition.sh](3fda54ad27_disk_fw_hdparm_transition.sh) | Recorded disk fw hdparm transition helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [56d4c6497f_remote_execute_vendor954.py](56d4c6497f_remote_execute_vendor954.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [5bd0f76385_finalize_disk_fw_results.py](5bd0f76385_finalize_disk_fw_results.py) | Finalizes evidence or result metadata for firmware state. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [5f9b5b71e1_extract_and_review_results.py](5f9b5b71e1_extract_and_review_results.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [63749bc609_collect_restoration.py](63749bc609_collect_restoration.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [67c755ee5d_run_disk_fw_six.sh](67c755ee5d_run_disk_fw_six.sh) | Executes or controls the archived workflow for firmware state. | Use as the corresponding case stage with its original workload settings and companion files. |
| [6f31c0428e_load_vendor_tools.py](6f31c0428e_load_vendor_tools.py) | Recorded load vendor tools helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [6f97eacf2e_remote_execute_disk.py](6f97eacf2e_remote_execute_disk.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [71e314ace7_remote_execute_disk.py](71e314ace7_remote_execute_disk.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [743c5e08e0_finalize_document_retest.py](743c5e08e0_finalize_document_retest.py) | Finalizes evidence or result metadata for firmware state. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [7adb4c9e68_remote_readonly.py](7adb4c9e68_remote_readonly.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [892e2d2f7a_run_hdparm_six.sh](892e2d2f7a_run_hdparm_six.sh) | Executes or controls the archived workflow for firmware state. | Use as the corresponding case stage with its original workload settings and companion files. |
| [8f533a9398_decode_smart.py](8f533a9398_decode_smart.py) | Analyzes recorded output for SMART data. | Use Python with the original raw artifact or log directory as identified in the file. |
| [96c3fc1007_prepare_document_jbod.sh](96c3fc1007_prepare_document_jbod.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [9796c7b795_restore_after_vendor954.sh](9796c7b795_restore_after_vendor954.sh) | Restores or cleans up resources for firmware state. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [9fd97dba2f_jbod_preparation_help_ro.sh](9fd97dba2f_jbod_preparation_help_ro.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [a266e19b52_probe_document_method_ro.sh](a266e19b52_probe_document_method_ro.sh) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [ac6222c530_restore_raid1_after_rejected_fw.sh](ac6222c530_restore_raid1_after_rejected_fw.sh) | Restores or cleans up resources for drive and virtual-drive layout. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [ac97f24628_collect_document_restoration.py](ac97f24628_collect_document_restoration.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [b4b83f0c33_restore_after_document_method.sh](b4b83f0c33_restore_after_document_method.sh) | Restores or cleans up resources for firmware state. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [c55378bdba_run_vendor954_six.sh](c55378bdba_run_vendor954_six.sh) | Executes or controls the archived workflow for firmware state. | Use as the corresponding case stage with its original workload settings and companion files. |
| [cf03d05caf_inspect_firmware.py](cf03d05caf_inspect_firmware.py) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [d0aad0d7b3_remote_operation.py](d0aad0d7b3_remote_operation.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [d1349aa185_remote_execute_disk.py](d1349aa185_remote_execute_disk.py) | Executes or controls the archived workflow for firmware state. | Use the original controller and selected test host with the archived worker/configuration. |
| [da0a656618_vendor_tools_precheck_ro.sh](da0a656618_vendor_tools_precheck_ro.sh) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [eaabfa4653_run_vendor_extraction.py](eaabfa4653_run_vendor_extraction.py) | Executes or controls the archived workflow for firmware state. | Use as the corresponding case stage with its original workload settings and companion files. |
| [ee683ea13a_run_disk_fw_six.sh](ee683ea13a_run_disk_fw_six.sh) | Executes or controls the archived workflow for firmware state. | Use as the corresponding case stage with its original workload settings and companion files. |
| [f7e53f2314_extract_vendor_tools.sh](f7e53f2314_extract_vendor_tools.sh) | Recorded extract vendor tools helper for firmware state. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [f971dc1d48_precheck_disk_ro.sh](f971dc1d48_precheck_disk_ro.sh) | Checks or captures evidence for firmware state. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
