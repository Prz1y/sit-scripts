# 20261021 host85 手动拔盘

Archived case material for RAID controller functions. Array and physical-drive state, hot spare, copyback, rebuild, import, patrol read, boot drive, or management cases.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [014e53dd75_raid5_precheck.sh](014e53dd75_raid5_precheck.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [105eb52355_raid5_ready.sh](105eb52355_raid5_ready.sh) | Recorded raid5 ready helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [11c50f4e34_final_restore.sh](11c50f4e34_final_restore.sh) | Restores or cleans up resources for physical drive removal or insertion. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [14d3cc44c8_raid5_locate_off.sh](14d3cc44c8_raid5_locate_off.sh) | Recorded raid5 locate off helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [1bbdbe6f20_final_restore.sh](1bbdbe6f20_final_restore.sh) | Restores or cleans up resources for physical drive removal or insertion. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [1e27bce86c_raid5_restore_original.sh](1e27bce86c_raid5_restore_original.sh) | Restores or cleans up resources for drive and virtual-drive layout. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [24f9623e0d_recover_s0.sh](24f9623e0d_recover_s0.sh) | Recorded recover s0 helper for physical drive removal or insertion. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [32c1545cf3_remote.py](32c1545cf3_remote.py) | Executes or controls the archived workflow for physical drive removal or insertion. | Use the original controller and selected test host with the archived worker/configuration. |
| [37fecbced9_raid5_after_pull.sh](37fecbced9_raid5_after_pull.sh) | Transfers or preserves the captured evidence for drive and virtual-drive layout. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [460a1ced01_rb_probe85_20261022.sh](460a1ced01_rb_probe85_20261022.sh) | Checks or captures evidence for physical drive removal or insertion. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [4b42270eb6_raid5_recover.sh](4b42270eb6_raid5_recover.sh) | Recorded raid5 recover helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [5cdf3c56fd_raid5_backup.sh](5cdf3c56fd_raid5_backup.sh) | Recorded raid5 backup helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [6a0a1ac454_85_20261021_104733.sh](6a0a1ac454_85_20261021_104733.sh) | Recorded 85 20261021 104733 helper for physical drive removal or insertion. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [7fcbda03d1_baseline.sh](7fcbda03d1_baseline.sh) | Recorded baseline helper for physical drive removal or insertion. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [864ac659c3_prepare_single_member.sh](864ac659c3_prepare_single_member.sh) | Carries out the recorded preparation or transition for physical drive removal or insertion. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [88383747a0_raid5_verified.sh](88383747a0_raid5_verified.sh) | Recorded raid5 verified helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [90842d32fc_raid5_recover.sh](90842d32fc_raid5_recover.sh) | Recorded raid5 recover helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [a0e36c9cf6_after_pull_s0.sh](a0e36c9cf6_after_pull_s0.sh) | Transfers or preserves the captured evidence for physical drive removal or insertion. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [ac996f5506_raid5_create.sh](ac996f5506_raid5_create.sh) | Recorded raid5 create helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [ad3d608073_raid5_verified.sh](ad3d608073_raid5_verified.sh) | Recorded raid5 verified helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [b3a82a6ac7_ready_to_pull.sh](b3a82a6ac7_ready_to_pull.sh) | Transfers or preserves the captured evidence for physical drive removal or insertion. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [b657d3ab6f_85_20261021_110030.sh](b657d3ab6f_85_20261021_110030.sh) | Recorded 85 20261021 110030 helper for physical drive removal or insertion. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [c54526c130_reconfigure_final_verify.sh](c54526c130_reconfigure_final_verify.sh) | Checks or captures evidence for physical drive removal or insertion. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [c72a5e7f5a_reconfigure_all_raid.sh](c72a5e7f5a_reconfigure_all_raid.sh) | Carries out the recorded preparation or transition for physical drive removal or insertion. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [c783aced6a_raid5_after_pull.sh](c783aced6a_raid5_after_pull.sh) | Transfers or preserves the captured evidence for drive and virtual-drive layout. | Use the recorded source paths and an appropriate evidence destination after checking the input case. |
| [cc7e4ffeb1_raid5_restore_original.sh](cc7e4ffeb1_raid5_restore_original.sh) | Restores or cleans up resources for drive and virtual-drive layout. | Use the matching pre-test baseline, accurate layout and authorized cleanup step from the original case. |
| [d630797bde_configure_10i_all8_raid5.sh](d630797bde_configure_10i_all8_raid5.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [d8d0a9c24f_verify_after_ssh_timeout.sh](d8d0a9c24f_verify_after_ssh_timeout.sh) | Checks or captures evidence for physical drive removal or insertion. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [eaa7847c1b_raid5_locate_off.sh](eaa7847c1b_raid5_locate_off.sh) | Recorded raid5 locate off helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [eb20aa3dc8_live_raid_precheck.sh](eb20aa3dc8_live_raid_precheck.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [f33baede7e_raid5_create.sh](f33baede7e_raid5_create.sh) | Recorded raid5 create helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [f3f60cafd2_raid5_ready.sh](f3f60cafd2_raid5_ready.sh) | Recorded raid5 ready helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [f4173f5ecd_raid5_backup.sh](f4173f5ecd_raid5_backup.sh) | Recorded raid5 backup helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
