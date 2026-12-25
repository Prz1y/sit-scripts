# 结果整理与交付辅助脚本

保留历史工作簿更新、保留原文件包结构的修改、截图、报告及附件处理、归档准备和回读检查脚本。许多脚本固定了工作簿、单元格集合、基线 JSON 或本地输出路径，需保留原文件并配套使用对应输入，不能直接作为通用工作簿修改命令。

文件保存在 `history/` 下。不同版本使用带哈希前缀的文件名；内容相同的来源共用一份归档文件。下表列出本类别涉及的来源组。多个来源组可能使用同一脚本，表中计数可能重叠。

| 来源组 | 对应的去重文件数 |
|---|---:|
| `project/24、稳定性测试-通用自动化` | 4 |
| `project/outputs/20261015_host85_用例更新` | 2 |
| `project/outputs/20261016_host85_第9项用例更新` | 2 |
| `project/outputs/20261020_host85_用例更新` | 2 |
| `project/outputs/20261020_host85_超级电容预检查` | 1 |
| `project/outputs/20261021_RAID1结果Excel更新` | 6 |
| `project/outputs/20261021_bootdrive_Excel更新` | 3 |
| `project/outputs/20261021_第10项手动拔盘Excel更新` | 3 |
| `project/outputs/20261021_第13项Excel更新` | 3 |
| `project/outputs/20261021_超级电容跨卡补测` | 1 |
| `project/outputs/20261022_硬盘同版本FW六次刷新` | 1 |
| `project/outputs/20261022_行52满盘直通Excel更新` | 2 |
| `project/outputs/20261022_行53RAID0Excel更新` | 2 |
| `project/outputs/20261022_读用例表` | 2 |
| `project/outputs/20261022_驱动卸载加载复测` | 1 |
| `project/outputs/20261023_交付核对` | 3 |
| `project/outputs/20261026_行57Excel更新` | 2 |
| `shared/20261013_raid10i_excel_archive` | 2 |
| `shared/20261013_raid10i_identification` | 3 |
| `shared/20261022_3260-10i测试报告` | 82 |
| `shared/20261022_RAID10i交接更新` | 1 |
| `shared/20261105_140443_SSD_RAID0_Excel更新` | 1 |
| `shared/common_ps3cli_20261013` | 25 |
| `shared/excel_update_20261014` | 4 |
| `shared/hii10i_85_20261014` | 3 |
| `shared/item09_excel_update_20261014` | 2 |
| `shared/item10_os_85_20261014` | 1 |
| `shared/item10_round2_20261020` | 3 |
| `shared/raid10i_cleanup_20261010` | 2 |
| `shared/raid10i_rename_20261010` | 5 |
| `shared/redfish10i_20261010` | 1 |
| `shared/redfish10i_bbu_20261014` | 1 |
| `shared/redfish10i_excel_20261010` | 2 |

通过 [SOURCE_INDEX.csv](../SOURCE_INDEX.csv) 查询原始文件名、来源文件或压缩包成员、归档位置及 SHA-256。去重后的历史目录用于源码归档，不能直接作为部署目录。复用前还原原始文件名并补齐所需配套输入。原有绝对路径和身份断言均已保留。

收录不代表测试通过。依赖、凭据处理及复用要求见[整理说明](../README.md)。
