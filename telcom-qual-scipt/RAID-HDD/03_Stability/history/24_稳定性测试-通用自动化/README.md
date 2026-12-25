# 24 稳定性测试-通用自动化

Archived case material for RAID reboot and power stability. Reboot/power-cycle preparation, launch, restart and post-cycle checks.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [023a3c88ce_20261030_172130_smoke_status.sh](023a3c88ce_20261030_172130_smoke_status.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [11ea75b8a9_20261030_164903_remote.py](11ea75b8a9_20261030_164903_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [1349743b96_20261030_172531_smoke_status.sh](1349743b96_20261030_172531_smoke_status.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [1a916bb68c_20261030_171300_tool_hash.sh](1a916bb68c_20261030_171300_tool_hash.sh) | Recorded tool hash helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [1db3281c49_20261030_171300_set_12_jbod.sh](1db3281c49_20261030_171300_set_12_jbod.sh) | Recorded set 12 jbod helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [20180f2019_20261102_085342_tty1_decode.sh](20180f2019_20261102_085342_tty1_decode.sh) | Analyzes recorded output for this case. | Use the case shell with the original raw artifact or log directory as identified in the file. |
| [315aa97203_20261102_084915_deeper_status.sh](315aa97203_20261102_084915_deeper_status.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [331efd1d9b_20261102_085350_tty1_fullscreen.sh](331efd1d9b_20261102_085350_tty1_fullscreen.sh) | Recorded tty1 fullscreen helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [3b724230e0_20261030_171900_slot4_diag.sh](3b724230e0_20261030_171900_slot4_diag.sh) | Recorded slot4 diag helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [3d031b758b_20261030_173200_launch_formal500.sh](3d031b758b_20261030_173200_launch_formal500.sh) | Executes or controls the archived workflow for this case. | Use as the corresponding case stage with its original workload settings and companion files. |
| [416deff385_20261030_172638_smoke_status.sh](416deff385_20261030_172638_smoke_status.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [4499239865_20261102_090215_current_loop_count.sh](4499239865_20261102_090215_current_loop_count.sh) | Analyzes recorded output for this case. | Use the case shell with the original raw artifact or log directory as identified in the file. |
| [455115774a_20261030_170527_remote.py](455115774a_20261030_170527_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [519f1141d2_20261030_171900_continue_jbod.sh](519f1141d2_20261030_171900_continue_jbod.sh) | Recorded continue jbod helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [62245adc4f_20261030_172312_smoke_status.sh](62245adc4f_20261030_172312_smoke_status.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [6890f4ae7f_20261030_172100_launch_smoke.sh](6890f4ae7f_20261030_172100_launch_smoke.sh) | Executes or controls the archived workflow for this case. | Use as the corresponding case stage with its original workload settings and companion files. |
| [71bb46e95c_20261030_172150_fio_targets.sh](71bb46e95c_20261030_172150_fio_targets.sh) | Recorded fio targets helper for FIO and workload measurements. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [7a774ee1eb_20261102_084724_progress_check.sh](7a774ee1eb_20261102_084724_progress_check.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [7f97c5314c_20261030_165947_remote.py](7f97c5314c_20261030_165947_remote.py) | Executes or controls the archived workflow for this case. | Use the original controller and selected test host with the archived worker/configuration. |
| [7fe9b5f89d_20261102_085156_situation_check.sh](7fe9b5f89d_20261102_085156_situation_check.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [85d21a53f9_20261030_171900_foreign_help.sh](85d21a53f9_20261030_171900_foreign_help.sh) | Captures usage or version details for foreign RAID configuration. | Use when checking the original command interface against the archived case. |
| [8e560b0069_20261030_171300_verify_backup.py](8e560b0069_20261030_171300_verify_backup.py) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [976cb5b7e5_20261102_085123_resume_precheck.sh](976cb5b7e5_20261102_085123_resume_precheck.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [9cd128c0b8_20261030_173150_smoke_complete_check.sh](9cd128c0b8_20261030_173150_smoke_complete_check.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a547e46946_20261030_172400_smoke_status.sh](a547e46946_20261030_172400_smoke_status.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a7ceeb2129_20261102_085912_formal_result_review.sh](a7ceeb2129_20261102_085912_formal_result_review.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [a8670f36df_20261030_171145_c3_pds.sh](a8670f36df_20261030_171145_c3_pds.sh) | Recorded c3 pds helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [aed41f6525_20261030_171800_set_jbod_after_delete.sh](aed41f6525_20261030_171800_set_jbod_after_delete.sh) | Recorded set jbod after delete helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [af9e920e3a_20261102_085735_counter_recheck.sh](af9e920e3a_20261102_085735_counter_recheck.sh) | Analyzes recorded output for this case. | Use the case shell with the original raw artifact or log directory as identified in the file. |
| [b173f8153f_20261030_170745_controllers_precheck.sh](b173f8153f_20261030_170745_controllers_precheck.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [c139067ddf_20261102_085327_tty1_screen.sh](c139067ddf_20261102_085327_tty1_screen.sh) | Recorded tty1 screen helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [cca4175db2_20261030_173500_formal_start_confirm.sh](cca4175db2_20261030_173500_formal_start_confirm.sh) | Recorded formal start confirm helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [cd9b56aa74_20261102_090100_path_hash_verify.sh](cd9b56aa74_20261102_090100_path_hash_verify.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [d2448ab5d2_20261030_172000_continue_from_s4.sh](d2448ab5d2_20261030_172000_continue_from_s4.sh) | Recorded continue from s4 helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [d333b71be4_20261030_171800_post_delete_audit.sh](d333b71be4_20261030_171800_post_delete_audit.sh) | Recorded post delete audit helper for this case. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [d7b389346f_20261102_085045_status_config.sh](d7b389346f_20261102_085045_status_config.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [ef8a720405_20261030_171300_existing_vendor_logs.sh](ef8a720405_20261030_171300_existing_vendor_logs.sh) | Finalizes evidence or result metadata for case evidence. | Review the named inputs and destination in the file, then use the case shell in the original project context. |
| [efe63b13f5_20261102_085250_login_resume_diag.sh](efe63b13f5_20261102_085250_login_resume_diag.sh) | Executes or controls the archived workflow for case evidence. | Use as the corresponding case stage with its original workload settings and companion files. |
| [fa7ce8267a_20261030_164903_precheck.sh](fa7ce8267a_20261030_164903_precheck.sh) | Checks or captures evidence for this case. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
