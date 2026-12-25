请完整阅读同目录 `DEVELOPMENT_PLAN_中文.md`，按其中的顺序与验收要求实施。

目标：把 IPv6 四口单向 TCP 用例 `ipv6_tcp_uni` 加进现有 `nic_stress_suite`，对应原 Excel“内核态功能测试”R65–R73。沿用现有入口和双模式；smoke 30 秒、formal 60 秒、四口并发、每口 8 流、MTU9000、NUMA 绑核、逐口带宽结果和完整恢复。

工作区源码：
`D:\working2\9月\中国电信天翼云海光JDM项目CX6 25GE网卡兼容性测试\nic_stress_suite`

原用例表：
`D:\working2\9月\中国电信天翼云海光JDM项目CX6 25GE网卡兼容性测试\网卡测试用例V0.9_20260623.xlsx`

干净工具归档需同步到：
`C:\Users\Prz1y\Documents\GitHub\telcom-qual-scipt\NIC\20261106_nic_stress_suite`

本轮执行代码、配置、文档开发，离线验证和干净归档同步。实机冒烟、正式启动和 GitHub push 不在本次开发任务中；等待用户后续执行指令。不得动运行中的测试，不恢复硬盘保护器，不改原压力用例参数，不把运行状态文件、日志或凭据放进源码归档。

不要只加一个 `-V` 选项就称完成。计划里已经写明配置、DAD、ring/pause、IPv6 防火墙、路由/NDP、正确源绑定、四口并发、取证、失败恢复和验证要求。先实现完整 IPv6 单项，避免同时重写 IPv4 性能矩阵或另造框架。

最终报告修改清单、实际验证结果、未实机验证边界、配置与运行方式，以及工作区/GitHub 文件夹的同步和 SHA-256 核对结果。
