# 以太网卡性能测试脚本说明

> 对应测试目录：`D:\working2\7月\天翼云网卡\测试\以太网卡性能测试\`
> 相关文档：`20260806_最终测试报告.md`、`nic_perf_test_终审报告.md`、`20260805全量测试初步分析.md`、`RP1000调优清单_20260807.md`、`RP1000性能测试总结_Bond参考_20260807.md`

## 1. 用途

RP1000 万兆光口卡（txgbe 驱动）双机对打性能测试（netperf），覆盖：

- TCP 单向 / 双向（MTU1500 / MTU9000 × 10 包长，4 口）
- UDP 单向 / 双向（4096B 起，5 包长）
- 延时（TCP_RR 1B）
- 日志检查（dmesg / ethtool 错误计数器 / BMC SEL）

当前配置（2026-08-06 客户口径）：双卡跨 socket 部署——71 端 `ens3f0/f1[socket0/NUMA1] + ens5f0/f1[socket1/NUMA5]`，对端 169 同构；netperf 绑核 ens3->NUMA3、ens5->NUMA6；4K 以下包长不测。

## 2. 脚本清单

| 脚本 | 作用 |
|---|---|
| `nic_perf_test.sh` | 主脚本（v5.2 基线，约 1179 行），包含环境调优、测试执行、判定、报告生成 |

## 3. 使用方法

### 3.1 前置条件

- 主控端（客户端）：**<CLIENT_HOST>**；服务端：**<SERVER_HOST>**（root / <SSH_PASS>，可用环境变量 `PEER_PASS` 覆盖）
- 双端安装：netperf（含 netserver）、sar（sysstat）、ethtool、ipmitool
- 本地 WSL 有 sshpass（1.10）

### 3.2 执行

```bash
bash nic_perf_test.sh dryrun      # 预检（不实际测试）
bash nic_perf_test.sh all         # 全量：TCP/UDP 单向+双向 + 延时 + 日志检查
# 或按阶段：
bash nic_perf_test.sh tcp_uni     # TCP 单向
bash nic_perf_test.sh udp_uni     # UDP 单向
bash nic_perf_test.sh tcp_bi      # TCP 双向
bash nic_perf_test.sh udp_bi      # UDP 双向
bash nic_perf_test.sh latency     # 延时
bash nic_perf_test.sh logcheck    # 日志检查
```

### 3.3 可配置参数（脚本头部）

| 参数 | 默认 | 说明 |
|---|---|---|
| `PEER_PASS` | <SSH_PASS> | 对端 root 密码（环境变量覆盖） |
| `NOMINAL_MBPS` | 10000 | 网口标称带宽 |
| `PASS_RATIO` | 90 | 达标百分比（判据 = 9000 Mbps） |
| `TEST_DURATION` | 10 | 每个包长 STREAM 测试秒数 |
| `RR_DURATION` | 30 | 延时测试秒数 |
| `TCP_SIZES` / `UDP_SIZES` | 4096 起 | 包长列表（已按客户口径裁剪 4K 以下） |

### 3.4 输出

`nic_perf_logs_<时间戳>/`：`console_output.log`（全程日志）、`result_summary.log`（结果汇总）、`nic_perf_detail.csv`（明细）、`测试数据报告.csv`（中文报告，UTF-8 BOM）

## 4. 判据

- 每口每包长带宽 ≥ 9000 Mbps（标称 90%）为 PASS
- 双向场景以 sar 采样交叉验证（tx+rx 与 iperf 读数对账）
- 日志检查：dmesg 时间窗过滤无网卡错误、ethtool 硬件错误计数器（rx_crc/rx_missed/tx_timeout）before/after 无增量、BMC SEL 无硬件错误

## 5. 剩余问题点

1. **UDP_BI MTU9000 4096B TX 临界 FAIL（唯一遗留性能问题）**
   - v5.2 剩 3 项（ens3f0 8686 / ens5f0 8315 / ens5f1 8798，差 202~685M），临界波动区 8315~9664，f0/f1 交替 FAIL 有随机性，单次结果不可作最终判定，需复测
   - 根因方向：txgbe 无 UDP GSO -> 4096B 双向时 TX 16 流 + RX 每包中断风暴抢同 socket 资源；已生效缓解 = RX 流数 4->2；待办调优方向 0（中断合并 rx-frames 单独验证）/1（TX 绑核跨 socket）/2（UDP -s 16M）
2. **2.2.0 驱动 TCP_UNI MTU1500 回归（若环境已升级驱动）**
   - v7 全量 2.2.0 双端时 TCP_UNI MTU1500 40 项 FAIL（7.7~9.0G vs 1.3.6.9 的 9.1~9.4G），UDP_UNI 4096B 新增 4 项 FAIL——疑似 2.2.0 小包/中包高 PPS 发送路径退化，需网迅确认；回滚路径 `/root/txgbe.ko.bak_1.3.6.9`
3. **UDP MTU1500 1472B cap 锁死层 = 驱动能力边界（非问题）**
   - 驱动无 UDP GSO，4096B+ 包 cap 到 1472B，PPS 上限 ~0.5M（1.3.6.9）/ ~0.66M（2.2.0），对应带宽 ≤7.5G；已向网迅问询（`D:\working2\7月\天翼云网卡\网迅问询_SP1000A_UDP_GSO.md`）
4. **终审报告 P0（出正式报告前需修复）**
   - sar 双向交叉验证逻辑缺陷：`sar_v` 永不 FAIL（判据写了"双向总流量 < 9G"才 FAIL，12 口万兆环境几乎不可能触发），双向方向性未达标无法被发现
   - 报告生成层 3 个严重问题（详见 `nic_perf_test_终审报告.md`），结论数据可能失真
5. **服务器残留清理**：71 上历史 `nic_perf_logs_*` 目录（含 tar.gz）待归档/清理，保留最终版
6. **最终测试报告未按用例组织**：需按用例 17 条组织、按原始 log 目录归档（注意 CSV 1472cap 重复键缺陷——MTU1500 下多包长 cap 到 1472 无法从 CSV 区分）

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_perf_test.sh](nic_perf_test.sh) | Runs the original two-host netperf case matrix for RP1000. | Use `bash nic_perf_test.sh dryrun` to inspect the plan. Match authorized test ports and peer settings before selecting a TCP/UDP or latency mode. |
