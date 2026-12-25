# 物理网口压力测试脚本说明

> 对应测试目录：`D:\working2\7月\天翼云网卡\测试\物理网口压力测试\`
> 测试结果：**OVERALL PASS**（48h 首轮，2026-07-31 ~ 08-02，详见 `report_48h_压力测试_最终.txt`）

## 1. 用途

12 口物理网口 48h iperf 持续打流压力测试（双机 71 <-> 169 对打），判定系统在 48h 压测下：

1. 系统健康：无系统日志 / BMC SEL 新增错误
2. 无丢包，每口带宽 ≥ 9.0 Gbit/s
3. 12 口同时压测（同业务网卡同时承受压力）

拓扑（项目约定）：71 = 192.168.<子网>.71，169 = 192.168.<子网>.169，子网号 = N*10+F，覆盖 ens1f0..ens6f1 共 12 对。

## 2. 脚本清单

| 脚本 | 运行位置 | 作用 |
|---|---|---|
| `stress_net48.sh` | 服务器（root） | 48h 压测主脚本，子命令：`server` / `client` / `check` / `status` / `report` / `stop` |
| `stress_local.sh` | **WSL**（本地） | 控制端封装：push 脚本 + start/status/report/fetch/stop |
| `start_tmux.sh` | 服务器 | 在 tmux 会话 `stress` 内启动 server/client（避免 SSH 断开中断） |
| `quick6.sh` | 71（客户端） | 6 口（ens4/5/6）TCP 单向 30s 快速验证（classic iperf -w 512k） |
| `tune_net.sh` | 服务器 | 套用 nic_perf_test.sh 的网络调优（sysctl + ring/offload/coalesce） |
| `clean_logs.sh` | 服务器 | 压测前清空系统日志（truncate，文件保留） |
| `fix_monitor.sh` | 服务器 | 修复版 monitor 重启 + check.log 归档重置（用于早期误报修复） |

## 3. 使用方法

### 3.1 推荐流程（本地 WSL 控制，注意必须用 WSL 内 sshpass）

```bash
# 在 WSL 中，与本脚本同目录：
./stress_local.sh start     # push 脚本到 71/169，169 起 server，71 起 client（默认 48h）
./stress_local.sh status    # 双端状态查询
./stress_local.sh report    # 从 71 取最终 PASS/FAIL 报告
./stress_local.sh fetch     # 拉回报告 + iperf 日志到 ./stress_results/
./stress_local.sh stop      # 双端停止测试
```

### 3.2 手动方式（服务器上直接执行）

```bash
# 169（服务端）：配 IP + 12 个 iperf server + sar + monitor
bash stress_net48.sh server
# 71（客户端）：配 IP + 预检 + 12 个 48h iperf client + sar + monitor
bash stress_net48.sh client
# 任意端：
bash stress_net48.sh check    # 单次健康快照
bash stress_net48.sh status   # 快速状态
# 71 上：
bash stress_net48.sh report   # 最终报告
# 任意端：
bash stress_net48.sh stop     # 停止测试与采集
```

tmux 方式（推荐长测）：

```bash
bash start_tmux.sh server    # 169 上
bash start_tmux.sh client    # 71 上
```

### 3.3 关键参数（stress_net48.sh 头部）

| 参数 | 默认 | 说明 |
|---|---|---|
| `TEST_DURATION` | 172800 | 48h（秒）；**快速预检用 `TEST_DURATION=60 bash stress_net48.sh client`** |
| `BW_THRESHOLD_G` | 9.0 | 每 10G 口带宽达标线 |
| `IPERF_WINDOW` | 512k | iperf -w 窗口 |
| `SETUP_IPS` | 1 | 置 0 跳过 IP 配置（如已配好） |
| `IPERF_FORCE` | - | 置 `iperf` 强制 classic iperf v2 |

### 3.4 依赖与资源

- 双端：iperf / iperf3（自动探测，iperf3 优先）、sar（sysstat）、ipmitool（BMC SEL，`BMC_IP` 为空时读本地 SEL）
- **磁盘**：48h sar 日志约 300MB/台（`/root/stress_net48/sar/`）
- 测试产物：`/root/stress_net48/`（iperf 日志、sar、check/、report）

## 4. 判据

- C1 系统健康：测试时间窗内 journalctl/dmesg 无网卡错误、BMC SEL 无新增（排除开机阶段 txgbe 正常初始化日志）
- C2 无丢包 + 带宽达标：12/12 口 ≥ 9.0G；sar EDEV 无 rxdrop/txdrop；ethtool 错误计数器无增量
- C3 同时压测：12 个 client 同时启动

## 5. 剩余问题点

1. **C1 判定误报需精确化**：首轮报告中 267 条 syslog 告警实为开机阶段 txgbe 驱动正常初始化日志（如 "63.008 Gb/s available PCIe bandwidth"、"SFP+: 5"），被宽泛关键字匹配误报——判定逻辑应对齐真实硬件错误计数器（ethtool rx_crc/rx_missed/tx_timeout + BMC SEL），而非关键字模式匹配；已修正说明见 `report_48h_压力测试_最终.txt` 的 C1 修正段
2. **iperf 告警 2 条未展开**：首轮报告 monitor 快照有 `iperf alerts: 2`，最终报告未逐条说明原因（建议复查 check.log 对应时间点）
3. **mode4/6 48h 压测收尾中**：物理口 48h 首轮（mode 无关的 12 口直连）已 PASS；binding mode4/6 的 48h 压测仍在收尾（mode1/2/4 已 PASS，见 `测试/绑定网口压力测试/summary_report.txt`）
4. **长测流程注意**：先 `TEST_DURATION=60` 快速预检确认带宽达标，再 tmux 后台部署正式 48h；启动后确认仅一个 monitor/client 进程再放行（历史双进程事故）

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [stress_local.sh](stress_local.sh) | Starts, checks, fetches and stops the configured two-host run from WSL. | Run beside stress_net48.sh and select `start`, `status`, `report`, `fetch` or `stop` as needed. |
| [stress_net48.sh](stress_net48.sh) | Runs the target-side 48-hour iperf test, monitoring and evidence. | Follow the original guide for the designated `server`, `client`, `monitor` and result actions. |
| [start_tmux.sh](start_tmux.sh) | Starts the selected server or client side of the long run in tmux. | `sudo bash start_tmux.sh <server-or-client>` with the approved topology and period. |
| [quick6.sh](quick6.sh) | Runs the six-port short TCP one-way check. | Configure the peer iperf service and expected client ports, then run on the assigned client. |
| [tune_net.sh](tune_net.sh) | Applies the NIC settings selected by the pressure procedure. | `sudo bash tune_net.sh <interface> [interface ...]` on the assigned host. |
| [fix_monitor.sh](fix_monitor.sh) | Restarts monitoring for the archived workflow and resets its check log. | Preserve the current monitor evidence first, then use only when a case requires replacing this suite's monitor. |
| [clean_logs.sh](clean_logs.sh) | Clears the original logs selected by the qualification script. | Archive the old logs before using this preparation step on the idle assigned host. |
