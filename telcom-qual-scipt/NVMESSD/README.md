# NVMe SSD Qualification Scripts

Scripts are grouped by test function. Companion files stay beside their entry
points.

| Directory | Purpose |
|---|---|
| [01_R101_R102_BMC事件监控](01_R101_R102_BMC事件监控/) | BMC drive insertion/removal event monitoring |
| [02_R103_温度阈值告警](02_R103_温度阈值告警/) | Temperature threshold alarm tools, grouped by drive capacity |
| [03_热插拔](03_热插拔/) | Hotplug scripts, userspace helpers, and usage documentation |
| [04_点灯](04_点灯/) | Drive status and location LED tools |
| [05_NVMe功能测试](05_NVMe功能测试/) | Firmware, logs, SMART, NVMe tools, format, erase, power-cycle, and driver tools |
| [06_NVMe性能测试](06_NVMe性能测试/) | Performance data collection |
| [07_SPDK环境准备](07_SPDK环境准备/) | SPDK preparation, build, binding, and restoration helpers |
| [08_NVMe长时间压力](08_NVMe长时间压力/README.md) | Long-duration stress script and latency-summary helper |
| [09_7.68T结果整理辅助](09_7.68T结果整理辅助/) | Workbook, screenshot, and result-processing helpers |
| [10_复用参考_未列为实测](10_复用参考_未列为实测/) | Reference scripts for firmware, FIO, hotplug, logs, and power cycling |

## Long-duration stress

Deploy [nvme_stress_test.sh](08_NVMe长时间压力/nvme_stress_test.sh) together with
[summarize_latency.py](08_NVMe长时间压力/summarize_latency.py). See the
[usage guide](08_NVMe长时间压力/README.md) for dependencies, parameters, monitoring,
and output files.
