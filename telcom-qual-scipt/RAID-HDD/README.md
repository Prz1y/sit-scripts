# RAID 与 HDD/SSD 兼容性测试脚本

本目录于 2026-11-06 从 MH221-5T 灵达 3260-10i 测试项目及已确认的共享工作目录整理而来，覆盖 HDD、SATA SSD 性能、RAID 功能、固件与驱动、BMC/Redfish 信息采集、超级电容、压力、稳定性及结果整理。

共收录 **942 份不同内容的文本脚本、6 个厂商可执行程序和 23 个配套文件**。厂商程序虽然使用 `.sh` 扩展名，实际为 ELF 二进制文件，同时保留了厂商原始 ZIP 包。共 1,653 个源文件及压缩包成员对应 971 个去重后的文件，按内容哈希合并了 682 个重复来源。

| 目录 | 内容 | 去重后文件数 |
|---|---|---:|
| [01_Performance](01_Performance/README.md) | 分别保留 HDD、SSD fio 主脚本，正式/短测配置、SSD 目标清单及持久运行脚本 | 48 |
| [02_Stress48h](02_Stress48h/README.md) | 四 VD 并发 48 小时压力测试，含准备、启动、监控及结果分析 | 24 |
| [03_Stability](03_Stability/README.md) | ctyun v1.8 原包、x86_64/aarch64 程序及历史循环测试启动、诊断脚本 | 54 |
| [04_Inventory](04_Inventory/README.md) | 控制器、PCIe、OS、IOMMU、硬盘映射及机器占用检查 | 45 |
| [05_Firmware_Driver](05_Firmware_Driver/README.md) | 固件操作、同版本刷新、驱动卸载加载及验证快照 | 63 |
| [06_RAID_Functions](06_RAID_Functions/README.md) | RAID 配置、盘状态、热插拔、热备、回拷、重建、Foreign 导入、巡读、初始化及 bootdrive | 402 |
| [07_Supercap](07_Supercap/README.md) | 单机及跨卡的数据准备、恢复、传输、校验和配置还原 | 156 |
| [08_BMC_Redfish](08_BMC_Redfish/README.md) | BMC/SEL、Redfish 采集及配套截图、记录脚本 | 23 |
| [09_ResultHelpers](09_ResultHelpers/README.md) | 历史 Excel 更新、归档打包、报告及本地结果核查脚本 | 156 |

使用时先阅读性能、压力或稳定性目录中的说明。`history/` 保存历史工作版本，包括前置条件排查、已被替代的尝试及验证辅助脚本。收录表示源文件可追溯，不代表对应测试通过；本次整理没有执行历史测试脚本。

## 来源查询与完整性校验

[SOURCE_INDEX.csv](SOURCE_INDEX.csv) 记录每个来源对应的归档文件、原始 SHA-256、归档 SHA-256、字节数及修改说明。压缩包内来源使用 `archive!member` 格式表示。来源别名对应以下目录：

```text
project = D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i
shared  = D:\working2\9月\zcode work space
```

完整的共享目录选取范围见 [COLLECTION.json](COLLECTION.json)。本次脚本整理不包含第三方依赖目录、自动生成的 fio job 文件、原始测试结果、报告、工作簿、固件镜像及驱动安装包；SSD 目标校验脚本依赖的目标 JSON 已包含。

内容相同的来源共用一份归档文件。历史脚本文件名带哈希前缀，用于区分原文件同名的不同版本。复用历史脚本组时，通过 `SOURCE_INDEX.csv` 还原原始文件名和目录关系；去重后的历史目录不能直接作为部署包使用。

在 Linux 中进入本目录后执行：

```bash
sha256sum -c SHA256SUMS.txt
```

除 11 份不同内容的 Python 辅助脚本外，其余文件保留源文件字节。这 11 份脚本对应 13 个来源文件，原来的硬编码 SSH 密码已改为读取 `os.environ["SSHPASS"]`，本地原文件保持不变。使用这些副本前，按本地凭据流程设置环境变量。其他历史远程执行脚本保留原有凭据查找路径，外部凭据文件未纳入本目录。

## 复用要求

本目录保存的是历史测试配置。控制器编号、BDF、序列号、设备路径、远端目录及输出位置均为当时的值。复用写盘、固件、驱动卸载加载、重建或电源操作前，核对实机身份、占用状态、系统盘排除情况及目标阵列布局。

Linux 侧依赖包括 Bash、fio、Python 3、`openpyxl`、`ps3cli`、tmux、smartmontools、sysstat/iostat、util-linux 及所选用例使用的工具。Windows 侧辅助脚本可能另需 WSL/sshpass、Paramiko、Pillow、python-docx、openpyxl 或原有 artifact 运行环境。复用前检查所选脚本的导入依赖和固定路径。

[VALIDATION.md](VALIDATION.md) 记录整理校验结果及适用范围。本次整理不修改工作簿判定，也不表示任何远端测试的当前状态。
