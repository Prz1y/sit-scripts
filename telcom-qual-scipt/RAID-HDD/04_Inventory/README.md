# 设备清单与身份检查脚本

采集 OS、控制器、PCIe、IOMMU、BMC 地址及硬盘映射，并检查机器占用状态。部分历史 OS 环境准备脚本会修改配置，使用前检查具体源码。

文件保存在 `history/` 下。不同版本使用带哈希前缀的文件名；内容相同的来源共用一份归档文件。下表列出本类别涉及的来源组。多个来源组可能使用同一脚本，表中计数可能重叠。

| 来源组 | 对应的去重文件数 |
|---|---:|
| `project/outputs/20261015_host85_第9项补测` | 1 |
| `project/outputs/20261021_host85_手动拔盘` | 3 |
| `project/outputs/20261022_定位12盘机器` | 2 |
| `shared/20261013_raid10i_identification` | 7 |
| `shared/20261013_raid10i_iommu_enable_01` | 9 |
| `shared/20261013_raid10i_item01_os_iommu` | 3 |
| `shared/common_ps3cli_20261013` | 1 |
| `shared/item10_round2_20261020` | 1 |
| `shared/precheck_raid.sh` | 1 |
| `shared/probe_3260_controller_ro.sh` | 1 |
| `shared/probe_3260_controller_summary_ro.sh` | 1 |
| `shared/probe_3260_current_ro.sh` | 1 |
| `shared/probe_3260_hardware_ro.sh` | 1 |
| `shared/probe_3260_iommu_ro.sh` | 1 |
| `shared/probe_nic_raid.sh` | 1 |
| `shared/raid_live_check_20261015` | 11 |

通过 [SOURCE_INDEX.csv](../SOURCE_INDEX.csv) 查询原始文件名、来源文件或压缩包成员、归档位置及 SHA-256。去重后的历史目录用于源码归档，不能直接作为部署目录。复用前还原原始文件名并补齐所需配套输入。原有绝对路径和身份断言均已保留。

收录不代表测试通过。依赖、凭据处理及复用要求见[整理说明](../README.md)。
