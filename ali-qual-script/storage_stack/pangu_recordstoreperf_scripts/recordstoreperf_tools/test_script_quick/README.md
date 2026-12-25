# Quick recordstoreperf case definitions

These are short variants with a reduced parameter selection for pipeline smoke checks. The launcher records them as quick runs.

## How to use

Start in the parent with `sudo bash run_quick_tests.sh <device-BDF> <registered-case>`. Keep the full-case tree with the quick cases for shared helpers.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [_common.sh](_common.sh) | Supplies shared workload execution functions. | Sourced by the case scripts in this directory. Keep the full case tree with the quick variants. |
| [01_seq_read.sh](01_seq_read.sh) | Sequential read. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 01_seq_read`. |
| [02_rand_read.sh](02_rand_read.sh) | Random read. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 02_rand_read`. |
| [03_seq_read_with_bg_randread_rs4048.sh](03_seq_read_with_bg_randread_rs4048.sh) | Sequential read with background random reads (RS4048). | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 03_seq_read_with_bg_randread_rs4048`. |
| [04_seq_read_with_bg_randread_rs16k.sh](04_seq_read_with_bg_randread_rs16k.sh) | Sequential read with background random reads (RS16K). | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 04_seq_read_with_bg_randread_rs16k`. |
| [05_rand_read_with_bgwrite.sh](05_rand_read_with_bgwrite.sh) | Random read with background writes. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 05_rand_read_with_bgwrite`. |
| [06_small_write_large_read.sh](06_small_write_large_read.sh) | Small writes and large reads. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 06_small_write_large_read`. |
| [07_rand_write.sh](07_rand_write.sh) | Random write. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 07_rand_write`. |
| [08_rand_write_1gbps.sh](08_rand_write_1gbps.sh) | Random write with the 1 GB/s workload. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 08_rand_write_1gbps`. |
| [09_overlap_write_amp.sh](09_overlap_write_amp.sh) | Overlapping writes and write amplification. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 09_overlap_write_amp`. |
| [10_low_pressure_rw_qos_nogc.sh](10_low_pressure_rw_qos_nogc.sh) | Low-pressure read/write QoS without GC. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 10_low_pressure_rw_qos_nogc`. |
| [11_heavy_bg_rw_read_qos.sh](11_heavy_bg_rw_read_qos.sh) | Read QoS with heavy background reads/writes. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 11_heavy_bg_rw_read_qos`. |
| [12_gc_waf_trim1.sh](12_gc_waf_trim1.sh) | GC write amplification with trim enabled. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 12_gc_waf_trim1`. |
| [13_gc_waf_trim0.sh](13_gc_waf_trim0.sh) | GC write amplification with trim disabled. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 13_gc_waf_trim0`. |
| [14_gc_rand_read_qos.sh](14_gc_rand_read_qos.sh) | Random-read QoS during GC. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 14_gc_rand_read_qos`. |
| [15_gc_rand_write_qos.sh](15_gc_rand_write_qos.sh) | Random-write QoS during GC. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 15_gc_rand_write_qos`. |
| [16_gc_read_stability.sh](16_gc_read_stability.sh) | Read stability during GC. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 16_gc_read_stability`. |
| [17_read_disturb_s1.sh](17_read_disturb_s1.sh) | Read disturb S1. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 17_read_disturb_s1`. |
| [18_read_disturb_s2.sh](18_read_disturb_s2.sh) | Read disturb S2. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 18_read_disturb_s2`. |
| [19_read_disturb_s3.sh](19_read_disturb_s3.sh) | Read disturb S3. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 19_read_disturb_s3`. |
| [20_read_disturb_s4.sh](20_read_disturb_s4.sh) | Read disturb S4. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 20_read_disturb_s4`. |
| [21_read_disturb_s5.sh](21_read_disturb_s5.sh) | Read disturb S5. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 21_read_disturb_s5`. |
| [22_data_retention.sh](22_data_retention.sh) | Data-retention stages. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 22_data_retention`. |
| [23_burst_read_qos.sh](23_burst_read_qos.sh) | Burst-read QoS. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 23_burst_read_qos`. |
| [24_hotspot_read_disturb.sh](24_hotspot_read_disturb.sh) | Hotspot read disturb. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 24_hotspot_read_disturb`. |
| [25_multistream_waf_disable.sh](25_multistream_waf_disable.sh) | Multi-stream write amplification with streams disabled. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 25_multistream_waf_disable`. |
| [26_multistream_waf_enable.sh](26_multistream_waf_enable.sh) | Multi-stream write amplification with streams enabled. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 26_multistream_waf_enable`. |
| [27_cmb_rand_write.sh](27_cmb_rand_write.sh) | CMB random writes. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 27_cmb_rand_write`. |
| [28_cmb_1gbps_write.sh](28_cmb_1gbps_write.sh) | CMB writes at the 1 GB/s workload. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 28_cmb_1gbps_write`. |
| [29_sgl_rand_read_qos.sh](29_sgl_rand_read_qos.sh) | SGL random-read QoS. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 29_sgl_rand_read_qos`. |
| [30_e2ecrc_rand_read_qos.sh](30_e2ecrc_rand_read_qos.sh) | E2E CRC random-read QoS. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 30_e2ecrc_rand_read_qos`. |
| [31_priority_read_qos.sh](31_priority_read_qos.sh) | Priority-read QoS. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 31_priority_read_qos`. |
| [32_gc_mixed_rw_with_small_io_probe_1_10.sh](32_gc_mixed_rw_with_small_io_probe_1_10.sh) | Mixed I/O during GC with a 1/10 small-I/O probe. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 32_gc_mixed_rw_with_small_io_probe_1_10`. |
| [33_gc_mixed_rw_with_small_io_probe_1_8.sh](33_gc_mixed_rw_with_small_io_probe_1_8.sh) | Mixed I/O during GC with a 1/8 small-I/O probe. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 33_gc_mixed_rw_with_small_io_probe_1_8`. |
| [34_gc_mixed_rw_with_small_io_probe_1_4.sh](34_gc_mixed_rw_with_small_io_probe_1_4.sh) | Mixed I/O during GC with a 1/4 small-I/O probe. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 34_gc_mixed_rw_with_small_io_probe_1_4`. |
| [35_gc_mixed_rw_with_small_io_probe_1_3.sh](35_gc_mixed_rw_with_small_io_probe_1_3.sh) | Mixed I/O during GC with a 1/3 small-I/O probe. | From the parent use `sudo bash run_quick_tests.sh <device-BDF> 35_gc_mixed_rw_with_small_io_probe_1_3`. |
