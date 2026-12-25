# RAID 功能测试辅助脚本

保留 RAID 布局准备与恢复、online/offline/JBOD 状态、手动热插拔观测、热备、回拷、带 I/O 重建、bootdrive、Foreign 导入、巡读、一致性校验及初始化等历史脚本。部分 Python 包装脚本内嵌远端 Shell 命令。涉及物理操作的项目仍需按原现场观测流程配合。

文件保存在 `history/` 下。不同版本使用带哈希前缀的文件名；内容相同的来源共用一份归档文件。下表列出本类别涉及的来源组。多个来源组可能使用同一脚本，表中计数可能重叠。

| 来源组 | 对应的去重文件数 |
|---|---:|
| `project/outputs/20261015_176_单盘RAID0` | 10 |
| `project/outputs/20261015_host85_六项测试准备` | 17 |
| `project/outputs/20261015_host85_第9项补测` | 6 |
| `project/outputs/20261020_host85_前置条件复测` | 13 |
| `project/outputs/20261021_host176_bootdrive` | 12 |
| `project/outputs/20261021_host176_bootdrive_JBOD` | 11 |
| `project/outputs/20261021_host176_热备_Copyback_重建` | 125 |
| `project/outputs/20261021_host85_手动拔盘` | 33 |
| `project/outputs/20261022_GHS_Copyback收口` | 6 |
| `project/outputs/20261022_host85_重建终态` | 2 |
| `project/outputs/20261022_硬盘同版本FW六次刷新` | 10 |
| `project/outputs/20261022_行52补记_行53更新` | 3 |
| `shared/20261022_3260-10i测试报告` | 2 |
| `shared/common_ps3cli_20261013` | 17 |
| `shared/hii10i_85_20261014` | 47 |
| `shared/item10_os_85_20261014` | 14 |
| `shared/item10_round2_20261020` | 79 |
| `shared/management_tools_20261013` | 1 |

通过 [SOURCE_INDEX.csv](../SOURCE_INDEX.csv) 查询原始文件名、来源文件或压缩包成员、归档位置及 SHA-256。去重后的历史目录用于源码归档，不能直接作为部署目录。复用前还原原始文件名并补齐所需配套输入。原有绝对路径和身份断言均已保留。

收录不代表测试通过。依赖、凭据处理及复用要求见[整理说明](../README.md)。
