# CTC NVMe 硬盘测试脚本集

## 验收结论

**PASS：按 6.4T/7.68T 项目执行记录，实际测试、启动、取证和环境支持脚本已归集；未执行模板和备用工具独立放在 10_复用参考_未列为实测，不计入实测清单。** 实测/支持代码 38 个，参考代码 11 个。

## 实测与支持脚本

| 分类 | 用例/用途 | 文件位置 |
|---|---|---|
| BMC 插入/拔出监控 | R101、R102 | 01_R101_R102_BMC事件监控/monitor.sh |
| BMC 温度阈值告警 | R103，按容量区分主机身份 | 02_R103_温度阈值告警/6.4T/probe.sh；02_R103_温度阈值告警/7.68T/probe.sh |
| 热插拔 | R059–R066 | 03_热插拔/nvme_hotplug_unified_v2.sh；nvme_hotplug_userspace.sh |
| 状态灯 | R030–R039 | 04_点灯/nvme_led_status_test.sh |
| 固件 | R053/R054 | 05_NVMe功能测试/02_FW升降级/ |
| 日志、SMART、NVMe 工具 | R069、R089–R095 | 05_NVMe功能测试/03_日志与SMART/、04_NVMe开源工具/ |
| 格式化/安全擦除 | R091/R116 | 05_NVMe功能测试/06_格式化与安全擦除/，以及 07_7.68T实测套件/cases.py |
| 独立上下电 | 7.68T R087 | 05_NVMe功能测试/07_7.68T实测套件/r087_power_cycle_768.sh、run_r087.sh |
| 驱动卸载/加载 | 7.68T R099 | 05_NVMe功能测试/07_7.68T实测套件/nvme_driver_unload_load_test.sh、run_driver.sh |
| 7.68T 用例执行 | R089–R093、R095、R091、R116 | 05_NVMe功能测试/07_7.68T实测套件/cases.py |
| 7.68T 结果收集/收尾 | 拉取结果、汇总、最终设备/日志检查 | 05_NVMe功能测试/07_7.68T实测套件/remote.py、pull_results.py、show_results.py、final_check.py |
| 性能数据采集 | 6.4T/7.68T 共用 | 06_NVMe性能测试/02_数据采集/collect.py |
| SPDK 环境准备/恢复 | R066 支持 | 07_SPDK环境准备/ |

7.68T 同批执行与结果整理脚本另有 09_7.68T结果整理辅助/，用于本轮 workbook 和截图处理。

## 