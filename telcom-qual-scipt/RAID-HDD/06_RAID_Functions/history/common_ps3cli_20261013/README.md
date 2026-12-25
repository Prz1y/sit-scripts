# common ps3cli 20261013

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [0e7ffd2f82_test_patrol_controls.sh](0e7ffd2f82_test_patrol_controls.sh) | Executes or controls the archived workflow for patrol read. | Use as the corresponding case stage with its original workload settings and companion files. |
| [1e5074a803_finalize_erase_status.py](1e5074a803_finalize_erase_status.py) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [3a2bdd485d_collect_erase_patrol.py](3a2bdd485d_collect_erase_patrol.py) | Checks or captures evidence for patrol read. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [42c02b621a_complete_short_common_commands.sh](42c02b621a_complete_short_common_commands.sh) | Recorded complete short common commands helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [5efde24e52_jbod_sanitize_and_patrol_area_20261014.sh](5efde24e52_jbod_sanitize_and_patrol_area_20261014.sh) | Recorded jbod sanitize and patrol area 20261014 helper for patrol read. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [5f05d63c76_read_raid_manual.py](5f05d63c76_read_raid_manual.py) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [60d92e21ba_test_jbod_commands_20261014.sh](60d92e21ba_test_jbod_commands_20261014.sh) | Executes or controls the archived workflow for drive and virtual-drive layout. | Use as the corresponding case stage with its original workload settings and companion files. |
| [74a84067ae_remote_common.py](74a84067ae_remote_common.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [758f08b1b2_deploy_erase_only.py](758f08b1b2_deploy_erase_only.py) | Carries out the recorded preparation or transition for this case. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [78b8eb35c5_inspect_erase_evidence.sh](78b8eb35c5_inspect_erase_evidence.sh) | Checks or captures evidence for case evidence. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [86e2346612_run_short_common_commands.sh](86e2346612_run_short_common_commands.sh) | Executes or controls the archived workflow for this case. | Use as the corresponding case stage with its original workload settings and companion files. |
| [92aa7bce7c_test_online_offline_20261014.sh](92aa7bce7c_test_online_offline_20261014.sh) | Executes or controls the archived workflow for this case. | Use as the corresponding case stage with its original workload settings and companion files. |
| [9d479addbc_upload_monitor.py](9d479addbc_upload_monitor.py) | Transfers or preserves the captured evidence for this case. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [bca04bf00e_launch_erase_cases.sh](bca04bf00e_launch_erase_cases.sh) | Carries out the recorded preparation or transition for this case. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [c7b2c72d2e_inspect_restore_and_jbod_help.sh](c7b2c72d2e_inspect_restore_and_jbod_help.sh) | Restores or cleans up resources for drive and virtual-drive layout. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [c9c1acd03d_extract_completion_events.sh](c9c1acd03d_extract_completion_events.sh) | Recorded extract completion events helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [d7937e0cc5_check_connection_20261014.py](d7937e0cc5_check_connection_20261014.py) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
