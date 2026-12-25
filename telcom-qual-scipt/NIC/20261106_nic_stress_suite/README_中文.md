# 网卡压力测试工具中文说明

本说明介绍工具的用途、配置、拓扑、结果输出和执行方式。启动前应确认目标机器、测试窗口和当前拓扑。

## 依赖与运行条件

| 位置 | 必需依赖 | 提供的命令/用途 |
|---|---|---|
| 两端 | Linux、Bash、Python 3.8+ | `/proc`、`/sys`、root 权限；Python 仅用标准库，不需 pip 安装第三方包 |
| 两端 | iproute2、ethtool | `ip`、路由/网口/bond 设置、网卡统计和可选通道设置 |
| 两端 | numactl | CPU 与 NUMA 内存绑定及实际策略验证 |
| 两端 | sysstat | `sar -n DEV 2` 网络采样 |
| 两端 | util-linux、coreutils | `taskset`、`stdbuf`；约束监控核与工具输出缓冲 |
| IB 用例两端 | perftest | `ib_write_bw`，需支持 `--run_infinitely`、`--report_gbits` 和所用 GID 参数 |
| IPv6 用例两端 | iputils、MFT | `ping -6 -M do`、`mlxlink -d BDF -c`；`ss` 随 iproute2 提供 |
| IPv6 用例中启用 firewalld 的两端 | nftables | `nft`；在 firewalld nftables 后端为本次测试流创建并恢复受限规则 |
| 两端 | ipmitool | 使用已配置的本地 IPMI 接口读取 BMC SEL，不在配置文件中保存凭据 |
| 两端 | systemd | `systemctl`、`journalctl`，查询服务与读取测试窗口日志 |
| 启用 firewalld 的两端 | firewalld 客户端 | `firewall-cmd`，添加/恢复仅限测试源地址和端口的临时规则 |
| DUT 主控端 | OpenSSH client | `ssh`，进行双机编排；对端 SSH 服务须可用 |
| DUT 使用密码认证时 | sshpass | `sshpass -e`；密码仅通过环境变量提供；SSH 密钥认证不需要它 |
| 持久终端 | tmux | 在既有窗口中前台运行，保持进度可见 |
| 两端 | iperf2 | 可使用随包的 `bin/iperf2`；需支持 `--sum-only` 与 `--txstart-time` |

随包 iperf2 为 x86-64 私有二进制，需满足其动态库依赖（可用 `ldd bin/iperf2` 检查）。更换架构或系统时，在兼容的空闲环境用 `vendor/` 源码编译，并修改 profile 的 `iperf_binary`。内核需要 bonding 和网卡 RDMA 支持；不由本工具安装/替换 OFED、固件或内核。运行期间需要足够的 `/dev/shm` 空间，结果收集目录也要有足够容量。

## 1. 范围、硬件与配置

本包对应原 Excel“内核态功能测试”R170–R195 的物理口、跨卡 bond 和 IB/RDMA 压力项，以及 R65–R73 的 IPv6 多口单向 TCP。用例范围不代表整本工作簿已经完成。

- CPU（两端相同）：`Hygon C86-4G/H (OPN:7447N)`，双路，每路 96 核、每核 2 线程。
- 网卡：Mellanox ConnectX-6 Lx 25GE，PCI `15b3:101f`，双卡四口。
- 驱动：`mlx5_core 25.01-0.6.0`；固件：`26.43.3608`。
- DUT/服务端/主控：`10.8.149.193`，SN `9800221307767056`。
- Peer/客户端：`10.8.149.134`，SN `9800221307646720`。
- 管理口：两端均为 `ens3f1`，不加入测试 bond。
- 本次配置：`profiles/cx6_25g.json`，包含身份、地址、CPU/内存、IRQ 池、并发数、时长和门槛。无密码。
- 这些地址和映射是本次环境记录，换机器或重启后仍需按实时 SN/MAC/BDF 核对。

## 2. 当前实际拓扑

两台服务器的同名端口分别直连。下列 A/B 仅表示按 BDF 和 NUMA 识别的两张逻辑网卡，不代表机箱物理槽位丝印。

```text
DUT .193                                   Peer .134
Card A / NUMA 0                            Card A / NUMA 0
 ens2f0np0 (port1) ───── 独立链路 ──────── ens2f0np0
 ens2f1np1 (port2) ───── 独立链路 ──────── ens2f1np1

Card B / NUMA 11                           Card B / NUMA 11
 ens5f0np0 (port3) ───── 独立链路 ──────── ens5f0np0
 ens5f1np1 (port4) ───── 独立链路 ──────── ens5f1np1
```

| 逻辑端口 | 两端接口名 | 两端 BDF | NUMA | DUT 测试地址 | Peer 测试地址 |
|---|---|---|---:|---|---|
| port1 | ens2f0np0 | 0000:01:00.0 | 0 | 192.168.230.193/24 | 192.168.230.134/24 |
| port2 | ens2f1np1 | 0000:01:00.1 | 0 | 192.168.231.193/24 | 192.168.231.134/24 |
| port3 | ens5f0np0 | 0000:95:00.0 | 11 | 192.168.232.193/24 | 192.168.232.134/24 |
| port4 | ens5f1np1 | 0000:95:00.1 | 11 | 192.168.233.193/24 | 192.168.233.134/24 |

| 端口 | DUT MAC | Peer MAC |
|---|---|---|
| port1 | 90:e3:17:0a:70:da | 38:25:f3:89:17:42 |
| port2 | 90:e3:17:0a:70:db | 38:25:f3:89:17:43 |
| port3 | 90:e3:17:0f:00:f2 | 90:e3:17:0a:6e:9a |
| port4 | 90:e3:17:0f:00:f3 | 90:e3:17:0a:6e:9b |

跨卡绑定在两端采用相同成员：

| bond | 成员 | DUT / Peer 地址 | mode1 活动口 / 备份口 |
|---|---|---|---|
| nst_bond0 | port1 + port3 | 192.168.240.193 / 192.168.240.134 | port1 / port3 |
| nst_bond1 | port2 + port4 | 192.168.241.193 / 192.168.241.134 | port4 / port2 |

mode2/4 使用 layer3+4 发包散列；mode4 验证 LACP。物理口和 RDMA 使用四个独立测试子网。所有压力流量当前方向为 Peer → DUT，两端均采集日志；不额外添加用例未要求的反向时长矩阵。

**mode6 拓扑要求：** ALB 的各成员口必须对测试目的端具备共享二层可达性。独立点对点链路不保证聚合吞吐；应先验证拓扑与冒烟，再按配置控制是否进入正式项，不降低 45G 门槛。

## 3. 测试矩阵与门槛

### IPv6 多口单向 TCP（可选配置）

`profiles/cx6_25g_ipv6.json` 只默认选择 `ipv6_tcp_uni`：四条同名直连口并发，Peer → DUT，每口 8 流、MTU9000、最大 RX/TX ring、pause RX/TX off。冒烟 30 秒，正式 60 秒；逐口参考门槛 22.5Gb/s。源地址、NUMA、CPU、内存与二进制路径均来自 profile。IPv6 不增加原压力项目的时长。

四个独立 /64 为 `fd42:7447:25:230::/64` 到 `fd42:7447:25:233::/64`，DUT 后缀 `::193`，Peer 后缀 `::134`；端口 24840–24843。地址为临时测试地址，执行时检查身份和冲突，等待 DAD，并验证路由、对端 MAC 和不分片巨帧 ping。

IPv6 profile 的应用核分别为 `16-19`、`20-23`、`160-163`、`164-167`，内存节点分别为 `0`、`0`、`11`、`11`。应用核使用相邻 NUMA 节点，内存仍绑定网卡节点；参数可按实际拓扑修改。运行中保存 `workload_affinity.json`，读取本次拥有的进程及各工作线程的真实 CPU 掩码、运行核、CPU 用量和 NUMA 映射。程序不以命令行参数代替实际落核证据。

`ipv6.scoped_firewall=true` 使用严格匹配测试入口接口、源/目的 IPv6 地址和 TCP 服务端口的临时规则，绕过这些测试流在 `filter_PREROUTING` 与 `filter_INPUT` 的过滤。它用于实现原用例要求的测试流不受防火墙过滤，并避免 IPv6 反向路径检查影响并发测试。服务端匹配目标端口，客户端匹配对端源端口；规则具有本 run 的唯一标记，结束时只删除本次规则。firewalld、其他接口及其策略保持运行；不修改全局反向路径检查设置。旧 profile 缺省不开启该模式。启用时要求 firewalld nftables 后端存在上述链，缺失则明确报告前提不足。

```bash
bash nic_stress.sh plan --mode formal --profile profiles/cx6_25g_ipv6.json
bash nic_stress.sh precheck --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh run --mode smoke --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh run --mode formal --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh restore --run /dev/shm/nic_stress_suite/controller/<run_id> --case ipv6_tcp_uni
```

选择顺序为 CLI `--case`、profile 的 `cases`、旧默认计划。旧 `cx6_25g.json` 不自动加入 IPv6；IPv6 profile 不会在该项结束后自动进入其他长测。完整计划启用 IPv6 时，按 60 秒、6 小时、24 小时、48 小时排序。

IPv6 输出目录为 `controller/<run_id>/ipv6_tcp_uni/`，含四口 `result.json`、R65–R73 `case_steps.json`、双端 raw ZIP、mlxlink/ethtool、sar、配置前后值和恢复记录。原 IPv4/IPv6 配置保留；仅恢复本次新建地址及本次配置。`restore` 拒绝操作仍有活动 owned worker 的 run。`/dev/shm` 是易失存储，不保证重启后可恢复；及时收集结果。

`-V` 是 iperf2 的 IPv6 参数；iperf3 参数含义不同。IPv6 的 `ipv6.socket_window` 缺省为 `"auto"`，不传 `-w`，使用 TCP 自动调节；原 IPv6 用例没有规定固定窗口。需要时可在该字段显式配置窗口，但实际大小仍受系统限制。原压力项目继续使用顶层 `socket_window`，不修改全局 sysctl。密码仍仅通过环境变量或 SSH key 使用。前台控制器可直接放在既有 tmux 终端运行；无需后台服务。

按用户确认：**有效标称带宽 = 聚合成员带宽之和 − 备份/热备成员带宽；门槛为有效标称带宽的 90%。**

| 顺序 | 用例 / Excel 行 | 同时运行对象 | 冒烟负载 | 正式负载 | 单对象门槛 |
|---|---|---|---:|---:|---:|
| 1 | bond mode1 / R171–R176 | 两个 bond | 30 秒 | 6 小时 | 22.5G |
| 2 | bond mode2 / R177–R182 | 两个 bond | 30 秒 | 6 小时 | 45G |
| 3 | bond mode4 / R183–R188 | 两个 bond | 30 秒 | 6 小时 | 45G |
| 4 | bond mode6 / R189–R194 | 两个 bond | 30 秒 | 6 小时 | 45G |
| 5 | IB/RDMA write / R195 | 四个 RDMA 口 | 约 30 秒 | 24 小时 | 22.5G/口 |
| 6 | 物理口 iperf / R170 | 四个物理口 | 30 秒 | 48 小时 | 22.5G/口 |

完整范围为 96 小时负载，建配置和恢复另计。配置中的 `formal_blocked_cases` 可显式声明未满足前提的项目；被阻拦项目仍计作缺项，不能作为整套完成。

`-w 512k` 是 TCP socket buffer/window，不是线上报文长度。物理口/mode1 使用 4 路 TCP 并发，mode2/4 使用已冒烟验证的 16 路。iperf 统一 `--txstart-time`，主控前台显示进度；IB 用 `--run_infinitely` 并由监督器按实际有效报告覆盖时长结束。

## 4. 单项工作流

1. 获取目标锁，记录配置和脚本哈希。
2. 核对 SN、MAC/永久 MAC、BDF、链路、NUMA 和工具；保存已有 fio 状态。
3. 采集接口/驱动统计、系统日志和 BMC SEL 基线。
4. 验证 numactl CPU/内存策略；准备临时测试地址或两个跨卡 bond。
5. 验证 ping、物理口对端 MAC、mode4 聚合状态；仅添加源地址和端口受限的临时防火墙规则。
6. 两端启动 `sar -n DEV 2`，启动本次拥有的服务端和客户端，在当前终端显示每口/每 bond 的带宽、时长和状态。
7. 周期保存进度、低带宽区间；网卡按实际带宽、计数器和日志继续。
8. 到时收集两端日志，按 PID + start_ticks + PGID 核对并停止本次进程，恢复临时配置。
9. 输出 CSV/JSON、原始日志 ZIP、SHA-256 清单和 Excel 行号映射。工具不直接写原 Excel；正式结果完整后再回填。

正式判定使用全程累计统计，不只用最后 120 个样本。低于门槛的区间、错误/丢弃增量和相关日志留待复核，不能用平均值覆盖断流。冒烟状态是 `SMOKE_PASS`，不代表正式 P。中断的连续压力必须重新计时，不把多段拼成一次 6/24/48 小时结果。

## 5. CPU、IRQ 和硬盘共存

| 物理口 | 应用核 | 内存节点 | 预留 IRQ 核池 |
|---|---|---:|---|
| ens2f0np0 | 4–7 | 0 | 12–13 |
| ens2f1np1 | 8–11 | 0 | 14–15 |
| ens5f0np0 | 180–183 | 11 | 188–189 |
| ens5f1np1 | 184–187 | 11 | 190–191 |

两端分别配置相同的核号。mode1 跟随活动口；mode2/4/6 聚合 worker 的应用核跨 NUMA 0/11，当前内存绑定 node0，可在配置中更改。

当前 `tune.irq=false`，**IRQ 核池存在不等于已经实际改写 IRQ affinity**。本次没有停 irqbalance、没有改存储 IRQ、没有启用队列数调优、没有改 OFED 或全局 sysctl。显式 IRQ 调优需要目标数据 IRQ 的识别和 irqbalance 排除条件；可选 combined channels 调优有修改前日志和恢复机制。


## 6. 结果到底存在哪里

### 6.1 脚本归档目录：代码、此次配置、说明和验证材料

```text
C:/Users/Prz1y/Documents/GitHub/telcom-qual-scipt/NIC/
  Hygon_7447N-ConnectX-6_Lx_25GE/20261106_nic_stress_suite/
```

这里保存源码、`profiles/`、`validation/` 和本说明；不把所有压力调试原始日志放进 Git 仓库。

### 6.2 Linux 运行时：DUT 主控和两端原始证据

DUT 上的汇总目录：

```text
/dev/shm/nic_stress_suite/controller/<run_id>/
  manifest.json                 配置快照、配置/代码哈希、版本、开始时间
  dut_inventory.json            DUT 身份、端口、CPU/NUMA、工具信息
  peer_inventory.json           Peer 信息及已运行的存储进程
  summary.csv / summary.json    各口或 bond 的带宽、门槛、状态、用例行号
  completion.json               正常结束后的整套状态；缺失不代表完成
  <case>/
    before.json / after.json    前后接口、驱动、IRQ 等快照
    affinity.json               numactl 验证及是否实际启用 IRQ 修改
    bond_setup.json             bond 设置；物理口则为 network_setup.json
    bond_verified.json          聚合状态和 mode4 LACP 验证
    connectivity.json          ping 和对端验证
    firewall.json              本次临时防火墙规则
    monitor_started.json        sar 启动状态和日志/BMC 基线
    progress.json               最新两端 worker 状态、尾部样本及累计统计
    cleanup.json                停止、恢复结果及末次日志/BMC
    result.json                 单项结果、缺项、复核线索及恢复状态
    dut_raw.zip / peer_raw.zip  两端完整 worker 原始文件
    *_transfer_manifest.json    每个文件的字节数和 SHA-256
```

两端 worker 原始目录分别为：

```text
DUT : /dev/shm/nic_stress_suite/runs/<run_id>/<case>/dut/
Peer: /dev/shm/nic_stress_suite/runs/<run_id>/<case>/peer/
```

其中有 `state.json`、`worker.log`、`port1.log`–`port4.log` 或 `bond0.log`/`bond1.log`、租约、现场保存/恢复 JSON；`monitoring/` 下有 `sar_dev2.log` 和其进程状态。iperf 日志含每 2 秒带宽及工具汇总；IB 日志含实际设备、GID、参数、周期带宽。state 中只保留最近 120 个样本及**全程累计**统计，完整输出保存在日志中。

运行时使用 RAM 目录以减少对 Peer 磁盘的日志写入；重启/掉电会丢失尚未收回的文件。单个工具日志当前上限 256MiB，超限保留已有原始日志并停止本次负载，不静默截断。

### 6.3 Windows 收集位置

本项目完整运行证据保存在以下目录，按收集时间新建 `collected_<时间戳>` 子目录：

```text
D:/working2/9月/中国电信天翼云海光JDM项目CX6 25GE网卡兼容性测试/nic_stress_suite/results/
```

工具归档不包含运行状态、测试结果、控制台日志、调试中间文件或 Python 缓存。原始结果应与工具目录分开保存。

## 7. 核心判定与自检

- 按目标接口检查错误/丢弃增量；接口计数、驱动统计、sar 输出或必需日志缺失时阻拦，不把缺失当作零。
- 全程累计统计用于判定；零速率区间保留，SUM/SUM-N 与总计行去重，不用近期窗口代替整段数据。
- RDMA 按有效报告覆盖计时；报告失流、覆盖不足或批量输出时间不明确时不通过。
- 有效标称值扣除备份/热备成员，正式时长完整执行，不按百分比放宽多小时持续时间。
- 核对 SN/MAC/BDF，并在启动前检查机器已有负载。
- 只回收已登记且 PID/启动时间/进程组身份匹配的本次子进程；停止后恢复临时配置。
- 缺少用例、正式时长或完整证据时明确记录缺项，不将整套标记完成。
- 单任务日志有 256MiB 安全上限，超限停止本次负载并保留已有日志，不静默截断。

`tests/` 是工具自检源码，可在 Linux 上运行以下命令；自检使用模拟数据和合成子进程，不启动网卡压力：

```bash
python3 -m unittest discover -s tests -v
```

实际网卡冒烟与长期稳定性仍须按测试矩阵执行。系统/BMC 事件的归因和 mode6 拓扑条件应结合对应证据复核。

## 8. 执行方式

确认后先将同一复核版同步到两端，再在 DUT 的现有 tmux 窗口进入部署目录运行。SSH 认证用已有密钥或 PEER_PASS 环境变量；配置无密码。

```bash
cd /root/ops_scripts_20261106_nic_stress
bash nic_stress.sh plan --mode formal --profile profiles/cx6_25g.json
bash nic_stress.sh precheck --profile profiles/cx6_25g.json
bash nic_stress.sh run --mode smoke --profile profiles/cx6_25g.json
bash nic_stress.sh run --mode formal --profile profiles/cx6_25g.json
```

`run` 始终占用当前终端；内部 worker 可后台运行，但由前台主控的租约和身份记录管理。配置声明的阻拦项保留缺项，其他独立用例继续。执行前确认机器、端口、拓扑和测试窗口。



mode6 不因预估带宽或直连拓扑被静态跳过，应实际执行并按 45G 门槛记录结果。拓扑可能限制实测速率，但不能代替测试结果。
