# hii10i 85 20261014

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [02c3d7093a_monitor_hot_spare_rebuild_85.sh](02c3d7093a_monitor_hot_spare_rebuild_85.sh) | Carries out the recorded preparation or transition for RAID rebuild. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [069a8f444d_execution_guard_ro.sh](069a8f444d_execution_guard_ro.sh) | Recorded execution guard ro helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [0b313701f2_state_force_and_rebuild_prepare.sh](0b313701f2_state_force_and_rebuild_prepare.sh) | Carries out the recorded preparation or transition for RAID rebuild. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [0e410a541d_spare_retest_precheck_ro.sh](0e410a541d_spare_retest_precheck_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [1c09571811_capture_verify_hotspare_completed.py](1c09571811_capture_verify_hotspare_completed.py) | Checks or captures evidence for hot spare. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [1f7803270f_build_final_capture.py](1f7803270f_build_final_capture.py) | Finalizes evidence or result metadata for this case. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [26c0fcbd95_prepare_hot_spare_retest_85.sh](26c0fcbd95_prepare_hot_spare_retest_85.sh) | Carries out the recorded preparation or transition for hot spare. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [2a7881820b_capture_reinsert_failure_ro.sh](2a7881820b_capture_reinsert_failure_ro.sh) | Recorded capture reinsert failure ro helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [2f6cc4f326_capture_hotspare_restored.py](2f6cc4f326_capture_hotspare_restored.py) | Restores or cleans up resources for hot spare. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [33ab0da00d_deploy_short.py](33ab0da00d_deploy_short.py) | Recorded deploy short helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [362ce3a64c_await_hotspare_completion_ro.sh](362ce3a64c_await_hotspare_completion_ro.sh) | Recorded await hotspare completion ro helper for hot spare. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [3ac786efc9_baseline_ro.sh](3ac786efc9_baseline_ro.sh) | Recorded baseline ro helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [3edd7c532f_interface_help_ro.sh](3edd7c532f_interface_help_ro.sh) | Captures usage or version details for this case. | Use when checking the original command interface against the archived case. |
| [3fdf60da17_monitor_physical_rebuild_85.sh](3fdf60da17_monitor_physical_rebuild_85.sh) | Carries out the recorded preparation or transition for RAID rebuild. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [43d272945a_capture_completed_round.py](43d272945a_capture_completed_round.py) | Recorded capture completed round helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [4551aa067a_run_precheck.py](4551aa067a_run_precheck.py) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [493f5cf7d3_build_restore_resume.py](493f5cf7d3_build_restore_resume.py) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [4bf325d5fc_restore_retry_precheck_ro.sh](4bf325d5fc_restore_retry_precheck_ro.sh) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [4ddd348cb0_verify_operator_reinsert_ro.sh](4ddd348cb0_verify_operator_reinsert_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [4e0eae79b7_item09_os_short.first_attempt.sh](4e0eae79b7_item09_os_short.first_attempt.sh) | Recorded item09 os short.first attempt helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [4eacbb0982_state_reserved_and_rebuild_prepare.sh](4eacbb0982_state_reserved_and_rebuild_prepare.sh) | Carries out the recorded preparation or transition for RAID rebuild. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [53cb838744_capture_short.py](53cb838744_capture_short.py) | Recorded capture short helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [54a714c82c_foreign_restore_help_ro.sh](54a714c82c_foreign_restore_help_ro.sh) | Restores or cleans up resources for foreign RAID configuration. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [5533b0b383_run_remote.py](5533b0b383_run_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [6a8fe15feb_item09_os_short.sh](6a8fe15feb_item09_os_short.sh) | Recorded item09 os short helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [6ef327583c_build_spare_restored_capture.py](6ef327583c_build_spare_restored_capture.py) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [7564b70e69_item10_precheck_ro.sh](7564b70e69_item10_precheck_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [860b4ddeb6_run_baseline.py](860b4ddeb6_run_baseline.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [8675768305_verify_monitor_start_ro.sh](8675768305_verify_monitor_start_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [88d663d6a6_verify_operator_pull_ro.sh](88d663d6a6_verify_operator_pull_ro.sh) | Transfers or preserves the captured evidence for this case. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [90933d0a80_verify_spare_monitor_start_ro.sh](90933d0a80_verify_spare_monitor_start_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a0e8290faa_fix_empty_inventory.py](a0e8290faa_fix_empty_inventory.py) | Recorded fix empty inventory helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [a7902660b2_capture_final_short.py](a7902660b2_capture_final_short.py) | Finalizes evidence or result metadata for this case. | Review the named inputs and destination in the file, then use Python in the original project context. |
| [aee399e239_restore_host85_layout.sh](aee399e239_restore_host85_layout.sh) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [b42b22de5d_build_complete_capture.py](b42b22de5d_build_complete_capture.py) | Recorded build complete capture helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [b69a4d9671_reinsert_inventory_ro.sh](b69a4d9671_reinsert_inventory_ro.sh) | Recorded reinsert inventory ro helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [b7b29acf45_spare_retest_reinsert_ro.sh](b7b29acf45_spare_retest_reinsert_ro.sh) | Executes or controls the archived workflow for this case. | Use as the corresponding case stage with its original workload settings and companion files. |
| [b80dc762e5_short_findings_ro.sh](b80dc762e5_short_findings_ro.sh) | Recorded short findings ro helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [bcf550e71a_restore_after_hotspare_retest_85.sh](bcf550e71a_restore_after_hotspare_retest_85.sh) | Restores or cleans up resources for hot spare. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [be408e865c_build_spare_restore.py](be408e865c_build_spare_restore.py) | Restores or cleans up resources for this case. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [cc566e2ba2_verify_hotspare_pull_ro.sh](cc566e2ba2_verify_hotspare_pull_ro.sh) | Transfers or preserves the captured evidence for hot spare. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [dab3504995_deploy_script.py](dab3504995_deploy_script.py) | Recorded deploy script helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [f065f07be5_fix_success_only_zip_verify.py](f065f07be5_fix_success_only_zip_verify.py) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [f984275a26_short_status_ro.sh](f984275a26_short_status_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [fbc1a76a4c_restore_after_foreign_clear.sh](fbc1a76a4c_restore_after_foreign_clear.sh) | Restores or cleans up resources for foreign RAID configuration. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [fea21da5a9_precheck_ro.sh](fea21da5a9_precheck_ro.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [fed4d13154_build_success_only_delivery.py](fed4d13154_build_success_only_delivery.py) | Recorded build success only delivery helper for this case. | Inspect its arguments, paths and companion files in the original case before using Python. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
