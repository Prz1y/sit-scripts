# 物理网口压力测试脚本说明

## 1. 用途

12 口物理网口 48h `iperf` 持续打流压力测试（双机对打），验证系统健康（`journalctl`/`dmesg` 与 BMC SEL）、无丢包且每口带宽 ≥ `9.0` Gbit/s，以及 12 口同时压测。

拓扑约定：每对测试口使用独立 `/24` 子网（`SUBNET = N*10+F`，覆盖 `ens1f0..ens6f1` 共 12 对），客户端后缀 `.71`、服务端后缀 `.169`。

## 2. 脚本清单

| 脚本 | 运行位置 | 作用 |
| --- | --- | --- |
| [stress_net48.sh](stress_net48.sh) | 服务器（root） | 48h 压测主脚本，子命令：`server` / `client` / `monitor` / `check` / `status` / `report` / `stop` |
| [stress_local.sh](stress_local.sh) | WSL（本地） | 控制端封装：推送 `stress_net48.sh` 并执行 `start` / `status` / `report` / `fetch` / `stop` |
| [start_tmux.sh](start_tmux.sh) | 服务器 | 在 tmux 会话 `stress` 内启动 `/root/stress_net48.sh <server\|client>`（默认 `client`） |
| [quick6.sh](quick6.sh) | 客户端主机 | 6 口（`ens4f0..ens6f1`）TCP 单向 30s 快速验证（classic `iperf -w 512k -p 5001`，日志在 `/root/quick6/`） |
| [tune_net.sh](tune_net.sh) | 服务器 | 网络参数调优（与上级 `../tune_net.sh` 相同，默认 `ens4f0..ens6f1`） |
| [clean_logs.sh](clean_logs.sh) | 服务器 | 压测前截断 `/var/log/*` 与 `audit.log`、重启 `rsyslog`/`auditd` 并重置 `systemd-journald`（谨慎使用，先归档旧日志） |
| [fix_monitor.sh](fix_monitor.sh) | 服务器 | 停止旧 `stress_net48.sh monitor`、备份并清空 `/root/stress_net48/check/check.log`，重新拉起单个 monitor |

## 3. 使用方法

### 3.1 本地 WSL 控制流程

`stress_local.sh` 要求必填环境变量 `SSHPASS`，可用 `SRV_CLIENT` / `SRV_PEER` 覆盖主机地址：

```bash
export SSHPASS='<ssh-password>'
export SRV_CLIENT='<client-ip>'
export SRV_PEER='<peer-ip>'

./stress_local.sh start     # 推送 stress_net48.sh，对端起 server，客户端起 client
./stress_local.sh status    # 双端状态查询
./stress_local.sh report    # 从客户端取最终 PASS/FAIL 报告
./stress_local.sh fetch     # 拉回报告、iperf 日志、check.log 与 sar_dev.log 到 ./stress_results/
./stress_local.sh stop      # 双端停止测试
unset SSHPASS
```

### 3.2 服务器端直接执行

```bash
# 对端（服务端）
bash stress_net48.sh server
# 客户端（可用 TEST_DURATION=60 做快速预检）
bash stress_net48.sh client
# 后台 tmux 启动（需先部署到 /root/stress_net48.sh）
bash start_tmux.sh server   # 或 client
# 检查 / 报告 / 停止
bash stress_net48.sh check
bash stress_net48.sh status
bash stress_net48.sh report
bash stress_net48.sh stop
```

### 3.3 关键参数（`stress_net48.sh`）

| 参数 | 默认 | 说明 |
| --- | --- | --- |
| `TEST_DURATION` | `172800` | 48h（秒），可通过环境变量覆盖 |
| `BW_THRESHOLD_G` | `9.0` | 每 10G 口带宽达标线（Gbit/s） |
| `IPERF_WINDOW` | `512k` | `iperf -w` 窗口 |
| `IPERF_INTERVAL` / `SAR_INTERVAL` | `2` | 采样间隔（秒） |
| `CHECK_INTERVAL` | `600` | `monitor` 健康快照周期（秒） |
| `SETUP_IPS` | `1` | 置 `0` 跳过 IP 自动配置 |
| `BMC_IP` / `BMC_PASS` | 空 | 为空时读取本地 BMC SEL |
| `IPERF_FORCE` | 空 | 指定 `iperf` 或 `iperf3`；为空时自动探测 |

> **脚本注释与实现差异提示**：`stress_net48.sh` 头部注释（第 39 行）写为优先使用 `iperf3`，但实际 `detect_iperf()` 实现（第 79–96 行）**优先选择经典 `iperf`（端口 `5001`）**，仅在未安装 `iperf` 时回退到 `iperf3`（端口 `5201`）。

## 4. 依赖与输出

- 依赖：`iperf` 或 `iperf3`、`sysstat`（`sar`）、`ipmitool`、`journalctl`（系统日志检查使用 `journalctl`）。
- 产物：`/root/stress_net48/`（`iperf/`、`sar/`、`check/`、报告文件）；48h `sar` 日志每台约 300 MB。
- 注意事项：避免重复启动多个 `monitor`/`client`；正式判定时应核对 `ethtool` 错误计数器与 BMC SEL，而非仅依赖宽泛 syslog 关键字匹配。
