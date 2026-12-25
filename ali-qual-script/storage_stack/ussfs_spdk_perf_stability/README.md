# USSFS and SPDK device tests

Use the original IEI workload or the architecture-appropriate single/multidrive wrapper. Supply the USSFS/SPDK-compatible FIO and binaries and match the targets to their PCI BDFs.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [ali_ussfs_perf_01_IEI_v1.2.sh](ali_ussfs_perf_01_IEI_v1.2.sh) | Original IEI USSFS performance case. | The header takes device name, BDF, SPDK directory and FIO directory. Review the case's driver changes and I/O setup before launch. |
| [aliResultParseTerse.py](aliResultParseTerse.py) | Summarizes the original FIO terse results. | Use `python2 aliResultParseTerse.py -h` for the file, result and workload arguments. |
| [arm_spdk_single_disk_performance_test_v1.sh](arm_spdk_single_disk_performance_test_v1.sh) | Runs ARM SPDK single-device performance. | `sudo bash arm_spdk_single_disk_performance_test_v1.sh <dev> <BDF> <SPDK-dir> <FIO-dir>`. |
| [arm_spdk_multi_disk_stability_test_v1.sh](arm_spdk_multi_disk_stability_test_v1.sh) | Runs ARM SPDK multi-device stability. | Configure the drive list and run `sudo bash arm_spdk_multi_disk_stability_test_v1.sh <SPDK-dir> <FIO-dir>`. |
| [spdk_single_disk_performance_test_v2.sh](spdk_single_disk_performance_test_v2.sh) | Runs the standard V2 single-device performance suite. | `sudo bash spdk_single_disk_performance_test_v2.sh <dev> <BDF> <SPDK-dir> <FIO-dir>`. |
| [spdk_single_disk_performance_test_v2_1012.sh](spdk_single_disk_performance_test_v2_1012.sh) | Retains the 1012 single-device performance variant. | `sudo bash spdk_single_disk_performance_test_v2_1012.sh <dev> <BDF> <SPDK-dir> <FIO-dir>` with the case-specific settings. |
| [spdk_multi_disk_stability_test_v3.sh](spdk_multi_disk_stability_test_v3.sh) | Runs the V3 multi-drive stability workload. | Set the drive list and run `sudo bash spdk_multi_disk_stability_test_v3.sh <SPDK-dir> <FIO-dir>`. |
| [spdk_multi_disk_stability_test_1022_preheat.sh](spdk_multi_disk_stability_test_1022_preheat.sh) | Runs the 1022 stability variant with a preheating phase. | Set drive and run settings, then `sudo bash spdk_multi_disk_stability_test_1022_preheat.sh <SPDK-dir> <FIO-dir>`. |
| [spdk_single_disk_performance_output_v2.py](spdk_single_disk_performance_output_v2.py) | Extracts metrics from the single-device FIO text log directory. | Set the result/log input described in the script and run it with Python 3 after the IO cases complete. |
