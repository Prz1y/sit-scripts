# 20261022 满盘直通性能测试

Archived case material for RAID/HDD and SATA SSD performance. FIO preparation, run control, workload settings and result analysis.

## How to use

Use the source index to find the original location and filename for the selected version. Several helpers expect the original project layout, companion files and case-specific inputs. Use the named case for replay and the saved results for evidence review.

## Files

| Archived file | Purpose | Use |
| --- | --- | --- |
| [04c4994990_gate_jbod.py](04c4994990_gate_jbod.py) | Recorded gate jbod helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using Python. |
| [0da15261dc_check_raid0_status.sh](0da15261dc_check_raid0_status.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [1450c65cf1_check_run_status.sh](1450c65cf1_check_run_status.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [713bca3e34_verify_jbod_state_20261022.sh](713bca3e34_verify_jbod_state_20261022.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [88abaf6b94_probe_old_raid0_seed.sh](88abaf6b94_probe_old_raid0_seed.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [99b7746158_prep_jbod_20261022.sh](99b7746158_prep_jbod_20261022.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [a443c6e3b6_prep_raid0_20261022.sh](a443c6e3b6_prep_raid0_20261022.sh) | Carries out the recorded preparation or transition for drive and virtual-drive layout. | Use the original authorized case step after verifying its assigned hardware, source files and recorded preconditions. |
| [a44eed73f3_analyze_raid0_20261022.py](a44eed73f3_analyze_raid0_20261022.py) | Analyzes recorded output for drive and virtual-drive layout. | Use Python with the original raw artifact or log directory as identified in the file. |
| [e6026a26fc_compare_raid0_round.sh](e6026a26fc_compare_raid0_round.sh) | Recorded compare raid0 round helper for drive and virtual-drive layout. | Inspect its arguments, paths and companion files in the original case before using the case shell. |
| [e6ee352031_check_raid0_pace.sh](e6ee352031_check_raid0_pace.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [f13f11c7f9_check_finish_20261022.sh](f13f11c7f9_check_finish_20261022.sh) | Checks or captures evidence for drive and virtual-drive layout. | Use the matching case stage and device mapping. Review its file/host inputs before collecting evidence. |
| [f8c516cbf2_analyze_jbod_20261022.py](f8c516cbf2_analyze_jbod_20261022.py) | Analyzes recorded output for drive and virtual-drive layout. | Use Python with the original raw artifact or log directory as identified in the file. |

## References

- [Original group guide](../../README.md)
- [File provenance and original paths](../../../SOURCE_INDEX.csv)
