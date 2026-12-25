# BMC 与 Redfish 辅助脚本

包含 BMC 地址、SEL、Redfish 清单及事件采集，以及本地证据整理脚本。历史资源 ID、主机名及凭据查找路径与原环境绑定，复用前核对。

文件保存在 `history/` 下。不同版本使用带哈希前缀的文件名；内容相同的来源共用一份归档文件。下表列出本类别涉及的来源组。多个来源组可能使用同一脚本，表中计数可能重叠。

| 来源组 | 对应的去重文件数 |
|---|---:|
| `project/outputs/20261021_host176_bootdrive` | 1 |
| `project/outputs/20261021_host176_bootdrive_JBOD` | 1 |
| `project/outputs/20261021_host176_热备_Copyback_重建` | 1 |
| `project/outputs/20261022_BMC网页补证更新` | 7 |
| `project/outputs/20261022_定位12盘机器` | 3 |
| `project/outputs/20261022_硬盘同版本FW六次刷新` | 1 |
| `project/outputs/20261022_驱动卸载加载复测` | 1 |
| `shared/common_ps3cli_20261013` | 1 |
| `shared/probe_3260_bmc_ip_ro.sh` | 1 |
| `shared/redfish10i_20261010` | 4 |
| `shared/redfish10i_bbu_20261014` | 4 |

通过 [SOURCE_INDEX.csv](../SOURCE_INDEX.csv) 查询原始文件名、来源文件或压缩包成员、归档位置及 SHA-256。去重后的历史目录用于源码归档，不能直接作为部署目录。复用前还原原始文件名并补齐所需配套输入。原有绝对路径和身份断言均已保留。

收录不代表测试通过。依赖、凭据处理及复用要求见[整理说明](../README.md)。
