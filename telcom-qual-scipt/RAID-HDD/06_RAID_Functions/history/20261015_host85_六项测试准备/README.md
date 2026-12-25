# 20261015 host85 六项测试准备

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [197a3be1ab_collect_logs.sh](197a3be1ab_collect_logs.sh) | Checks or captures evidence for case evidence. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [253161f892_foreign_import.sh](253161f892_foreign_import.sh) | Recorded foreign import helper for foreign RAID configuration. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [26f87f6b04_precheck.sh](26f87f6b04_precheck.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [2afc38b8d1_prepare_init.sh](2afc38b8d1_prepare_init.sh) | Carries out the recorded preparation or transition for this case. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [2cf81de619_foreign_make_good.sh](2cf81de619_foreign_make_good.sh) | Recorded foreign make good helper for foreign RAID configuration. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [37ec801ed7_progress.sh](37ec801ed7_progress.sh) | Recorded progress helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [444d745296_remote.py](444d745296_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [57caa5be84_cc_patrol.sh](57caa5be84_cc_patrol.sh) | Recorded cc patrol helper for patrol read. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [67869d6c09_foreign_prepare.sh](67869d6c09_foreign_prepare.sh) | Carries out the recorded preparation or transition for foreign RAID configuration. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [680081fbca_foreign_help.sh](680081fbca_foreign_help.sh) | Captures usage or version details for foreign RAID configuration. | Use when checking the original command interface against the archived case. |
| [719c789fe4_foreign_removed.sh](719c789fe4_foreign_removed.sh) | Recorded foreign removed helper for foreign RAID configuration. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [771733b6ee_foreign_recovery_help.sh](771733b6ee_foreign_recovery_help.sh) | Captures usage or version details for foreign RAID configuration. | Use when checking the original command interface against the archived case. |
| [89710ad0db_log_status.sh](89710ad0db_log_status.sh) | Checks or captures evidence for case evidence. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [98c0f40ba5_foreign_inspect.sh](98c0f40ba5_foreign_inspect.sh) | Checks or captures evidence for foreign RAID configuration. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [c50129db04_render_terminal.py](c50129db04_render_terminal.py) | Creates or checks a report, image or result summary for this case. | Use Python with the matching raw output and report/image destinations specified in the file. |
| [d8f174c50b_final_gate.sh](d8f174c50b_final_gate.sh) | Finalizes evidence or result metadata for this case. | Review the named inputs and destination in the file, then use the case shell in the original project context. |
| [e1bb795f8a_help.sh](e1bb795f8a_help.sh) | Captures usage or version details for this case. | Use when checking the original command interface against the archived case. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
