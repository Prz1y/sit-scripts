# 稳定性测试包与循环测试辅助脚本

[`ctyun_reboot_script_v1.8.zip`](ctyun_reboot_script_v1.8.zip) 按项目原始字节保留，包内文件也已整理到 [`ctyun_reboot_script_v1.8/`](ctyun_reboot_script_v1.8/)。

每个架构目录包含 `ctyun_cycle_launch.sh`、`ctyun_system_check.sh` 和 `ctyun_system_info.sh`。这 6 个文件虽然以 `.sh` 结尾，实际为 Linux ELF 可执行程序：x86_64 的 machine 值为 62，aarch64 为 183。应在匹配架构的 Linux 上直接执行，不能通过 `bash` 运行，也不能用 `bash -n` 判断其语法。

在已授权测试主机上选择对应架构，查看厂商接口：

```bash
chmod +x ctyun_cycle_launch.sh ctyun_system_check.sh ctyun_system_info.sh
./ctyun_cycle_launch.sh --help
```

已记录的重启轮次在目标、布局和占用检查通过后使用以下命令：

```bash
./ctyun_cycle_launch.sh --power=reboot --loop=500 --flag=run --disk=all
```

DC/AC 参数及所需 BMC 参数以厂商帮助为准。以上命令为历史执行记录；复用前需核对 `--disk=all` 在实机上的设备选择方式，排除系统盘的破坏性操作，并保持用例授权的循环次数。

`history/` 包含历史启动、短测、续跑诊断、目标检查及日志归档辅助脚本。通过 `../SOURCE_INDEX.csv` 查询原始脚本组及文件名。本目录不包含循环结果归档，也不据此宣称任何历史轮次已完成；完成情况应以厂商计数、最终日志及用例要求的完成证据判断。
