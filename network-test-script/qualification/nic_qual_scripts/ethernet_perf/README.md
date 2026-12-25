# 以太网卡性能测试脚本说明

## 1. 用途

RP1000 万兆光口卡（`txgbe` 驱动）双机对打性能测试（`netperf`），覆盖：

- TCP 单向 / 双向（MTU 1500 / MTU 9000 × 10 包长）
- UDP 单向 / 双向（`4096` B 起，5 包长）
- 延时（`TCP_RR` 1B）
- 日志检查（`dmesg`、系统日志优先 `/var/log/messages` 回退 `/var/log/syslog`、`ethtool` 错误计数器、BMC SEL）

## 2. 脚本清单

| 脚本 | 作用 |
| --- | --- |
| [nic_perf_test.sh](nic_perf_test.sh) | 主脚本（含环境调优、测试执行、判定、报告生成与状态恢复） |

## 3. 使用方法

### 3.1 前置条件

- 主控端（客户端）通过 SSH 协调对端（`<peer-ip>`）：
  - `PEER_PASS`：**必填**环境变量（脚本以 `: "${PEER_PASS:?Set PEER_PASS env var}"` 强制校验，无默认值）。
  - `PEER_IP`：可选环境变量覆盖对端管理口 IP。
- 双端安装：`netperf`（含 `netserver`）、`numactl`、`sysstat`（`sar`）、`sshpass`、`gawk`、`dmidecode`、`ethtool`、`ipmitool`（缺包提示兼容 `apt-get` / `dnf` / `yum`）。

### 3.2 执行

```bash
export PEER_IP='<peer-ip>'
export PEER_PASS='<peer-ssh-password>'

bash nic_perf_test.sh dryrun      # 快速验证（2口/2包长/2秒）
bash nic_perf_test.sh all         # 全量：TCP/UDP 单向+双向 + 延时 + 日志检查
# 或按阶段：
bash nic_perf_test.sh tcp_uni     # TCP 单向
bash nic_perf_test.sh udp_uni     # UDP 单向
bash nic_perf_test.sh tcp_bi      # TCP 双向
bash nic_perf_test.sh udp_bi      # UDP 双向
bash nic_perf_test.sh latency     # 延时
bash nic_perf_test.sh logcheck    # 日志检查
unset PEER_PASS
```

### 3.3 关键配置（脚本头部）

| 参数 | 默认 | 说明 |
| --- | --- | --- |
| `PEER_PASS` | （必填环境变量） | 对端 root 密码，未设置则直接退出 |
| `PEER_IP` | （环境变量可覆盖） | 对端管理口 IP |
| `NOMINAL_MBPS` | `10000` | 网口标称带宽（Mbps） |
| `PASS_RATIO` | `90` | 达标百分比（判据 = `9000` Mbps） |
| `TEST_DURATION` | `10` | 每个包长 STREAM 测试秒数 |
| `RR_DURATION` | `30` | 延时测试秒数 |
| `PORT_LIST` | `ens3f0:14 ens3f1:15 ens5f0:20 ens5f1:21` | 测试网口与子网映射，按实机修改 |
| `TCP_SIZES` | `4096 8192 16384 32768 65536 131072 262144 524288 1048576 2097152` | TCP 包长列表 |
| `UDP_SIZES` | `4096 8192 16384 32768 65536` | UDP 包长列表 |

### 3.4 输出

`nic_perf_logs_<时间戳>/`：`console_output.log`（全程日志）、`result_summary.log`（结果汇总）、`nic_perf_detail.csv`（明细）、`测试数据报告.csv`（中文报告，UTF-8 BOM）。

## 4. 判据与已知注意事项

- 每口每包长带宽 ≥ `9000` Mbps（标称 `90%`）为 PASS；双向场景以 `sar` 采样交叉验证；日志检查核对 `dmesg`、`ethtool` 错误计数器前后增量及 BMC SEL。
- 历史问题提示：
  - `txgbe` 无 UDP GSO 时 MTU 1500 下大包受限于 `1472B` 帧载荷；双向 4096B UDP 曾出现临界波动，需结合多轮原始数据复核。
  - 早期终审提示原 `sar` 双向交叉验证存在偏宽逻辑，正式出报告时须人工复核双端各方向 `sar` 窗口与 CSV 键名。
