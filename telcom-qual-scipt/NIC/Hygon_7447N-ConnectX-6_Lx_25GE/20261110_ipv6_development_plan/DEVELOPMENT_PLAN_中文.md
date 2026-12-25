# 在 nic_stress_suite 中新增 IPv6 测试：Luna 开发任务书

## 1. 本次决定与交付范围

用户最新决定：将 IPv6 测试加入现有 `nic_stress_suite`，由用户手动将本计划交给 Luna 开发。本次交付是开发计划，没有修改测试代码，没有部署或启动测试。

新增用例 ID 固定为 `ipv6_tcp_uni`，对应原 Excel `内核态功能测试` R65–R73 的“IPV6多口单向带宽测试TCP”。继续使用 `nic_stress.sh` 作为唯一入口，沿用 smoke/formal、双机控制器、numactl、目标锁、进程归属、终端进度、日志归档和结果格式。

本轮开发范围只包含这项 IPv6 测试及其必要的配置、恢复、验证和文档。原以太网脚本的 IPv4 TCP/UDP 包长矩阵及 TCP_RR 适配属于后续独立任务；不要借这次改动重写它。现有 bond/IB/物理口用例保持既有参数、时长和结果行为。

IPv6 的正式流量时长按原用例为 **60 秒**；smoke 默认 **30 秒**。不要为“跑一晚上”把 IPv6 改成 6 小时，也不要将其描述成已经实现了上一轮讨论的 5～6 小时以太网性能全套。

## 2. 已核对的源码与开发基线

工作目录：

```text
D:\working2\9月\中国电信天翼云海光JDM项目CX6 25GE网卡兼容性测试\nic_stress_suite
```

干净工具归档：

```text
C:\Users\Prz1y\Documents\GitHub\telcom-qual-scipt\NIC\20261106_nic_stress_suite
```

2026-11-10 已做静态核对：上面两处的 `controller.py`、`lib/common.py`、`profiles/cx6_25g.json`、`README_中文.md` 哈希一致。Luna 开始前对实际要修改的文件再核对一次，避免覆盖用户之后的修改。这是文件基线，不是当前服务器状态。

原以太网脚本位于 `以太网卡性能测试/nic_perf_test.sh`。它的 `iface_ip()` 生成 IPv4 地址，主流程使用 IPv4 ping，CLI 没有 IPv6 用例；`netperf -V` 用于获取版本。不能因为底层 netperf 支持 IPv6 就宣称脚本已经支持 IPv6。

现有 suite 中需要注意的实际实现：

| 位置 | 当前行为 | 本次处理 |
|---|---|---|
| `controller.py: CASE_ROWS` | 只有 bond、IB、physical | 添加 `ipv6_tcp_uni: (65, 73)` |
| `plan()` | 固定生成旧六类用例，并按正式时长排序 | 仅在新 IPv6 配置启用时加入新项，默认 60 秒；保持旧 profile 的计划一致 |
| `targets()` | 非 bond 返回原 `ports`，流量使用 `address` | IPv6 必须复制 target 后选择 `ipv6_address`，不能原地覆盖 IPv4 配置 |
| `Runner.run_case()` | 非 bond 走 `common.network_prepare`，非 IB 走 iperf | IPv6 必须有自己的准备、连通检查和恢复分支；iperf 两端加 `-V` |
| `lib/common.py: network_prepare()` | 检查已有 IPv4、添加 `address`；未处理 IPv6 DAD/MTU/ring/pause | 新增小模块 `lib/ipv6.py` 承担 IPv6 特有配置，避免改变旧分支行为 |
| `common.connectivity()` | 普通 ping 与 neigh 查询，没有显式 IPv6/source 校验 | 新项使用显式 IPv6 ping、源地址、路由和 NDP 校验 |
| `common.firewall_prepare()` | 富规则固定 `family="ipv4"`、`/32` | 支持请求中的地址族，缺省仍是 IPv4；IPv6 使用 `ipv6` 与 `/128` |
| `Runner.run_case()` 的 finally | 非 bond 固定调用 `common.network_restore` | 为 IPv6 选择 `ipv6.restore`，不能漏恢复或误调用 IPv4 恢复 |
| `lib/traffic.py` | 已有 owned worker、lease、iperf SUM/SUM-N 解析和累计统计 | 直接复用；只有有证据证明 IPv6 输出格式不兼容时才做最小修改 |
| `lib/monitoring.py` | 已有两端 `sar -n DEV 2` 和目标接口统计 | 复用并核对请求字段，确保只判断四个测试口 |
| `remote_agent.py` | 模块名白名单 | 增加 `ipv6`，保留现有 action 访问限制 |
| `main()/Runner.run()` | CLI 可选 case，未指定时会跑整个计划 | 新 profile 提供明确默认选项，防止只想跑 IPv6 却启动后续 6/24/48 小时项目 |

不要从旧 netperf 脚本带入 `pkill`、`ip addr flush`、全局停 firewalld/irqbalance、全局 sysctl 或 UDP 包长截断逻辑。

## 3. 用例要求与通过口径

原始用例文件：

```text
D:\working2\9月\中国电信天翼云海光JDM项目CX6 25GE网卡兼容性测试\网卡测试用例V0.9_20260623.xlsx
sheet: 内核态功能测试
rows: 65-73
```

| Excel 行 | 必须实现的内容 | 需要留下的证据 |
|---|---|---|
| R65 | 双机四口分别配置 IPv6，四口同时发流，MTU 9000 | 两端地址、MTU、端口映射和四口并发记录 |
| R66 | IPv6 连通 | ping、源地址/出接口路由、对端 NDP/MAC；防火墙采用测试源/端口受限规则，记录与原文“停防火墙”的实现差异 |
| R67 | 查询 ring 最大值并设置 | 每个测试口修改前、支持最大值、修改后读回 |
| R68 | Pause RX/TX 关闭 | 两端每口 before/after；失败不得声称该步骤完成 |
| R69 | NIC NUMA 与 CPU 映射 | BDF、NUMA、CPU/SMT 拓扑、实际应用核和内存绑定 |
| R70 | DUT 四口分别启动 iperf2 IPv6 server | 四个监听地址/端口、完整命令、进程身份、日志 |
| R71 | Peer 四口并发 client，正式 60 秒，每口默认 8 流 | 四口客户端及服务端原始结果、有效时长、退出码 |
| R72 | 两端保存结果、`ethtool -S`、NVIDIA `mlxlink -d BDF -c` | 按端口保存完整输出与命令退出码 |
| R73 | 汇总前面所有步骤 | 四口结果和步骤覆盖清单，不能仅因进程启动成功判完成 |

原 IPv6 行未另列百分比，沿用项目既有网络性能基准：每口标称 25 Gb/s，参考门槛 90%，即 **22.5 Gb/s/口**。这是继承的项目口径，应在配置与结果里注明来源。四口合计 90 Gb/s 只供展示，不能替代逐口判定。

测试方向为 Peer `.134` → DUT `.193`。本项不增加 IPv6 双向、UDP、bond、RDMA、MTU1500 或包长遍历。

## 4. 本机型的 profile 数据

以下是现有项目配置记录，执行前应读取机器身份与接口对应关系；它们不是免核对的永久映射。

- CPU：`Hygon C86-4G/H (OPN:7447N)`。
- NIC：`Mellanox ConnectX-6 Lx 25GE`，双卡四口。
- DUT：`10.8.149.193`，机箱 SN `9800221307767056`。
- Peer：`10.8.149.134`，机箱 SN `9800221307646720`。
- 管理口：两端 `ens3f1`，从配置与统计判定目标中排除。
- IPv6 地址为本计划新建议的测试 ULA，尚未配置到服务器；执行前检查冲突。

| port | 两端接口 / BDF | NUMA | DUT IPv6 /64 | Peer IPv6 /64 | 应用核 | 预留 IRQ 核 |
|---|---|---:|---|---|---|---|
| port1 | `ens2f0np0` / `0000:01:00.0` | 0 | `fd42:7447:25:230::193` | `fd42:7447:25:230::134` | `4-7` | `12-13` |
| port2 | `ens2f1np1` / `0000:01:00.1` | 0 | `fd42:7447:25:231::193` | `fd42:7447:25:231::134` | `8-11` | `14-15` |
| port3 | `ens5f0np0` / `0000:95:00.0` | 11 | `fd42:7447:25:232::193` | `fd42:7447:25:232::134` | `180-183` | `188-189` |
| port4 | `ens5f1np1` / `0000:95:00.1` | 11 | `fd42:7447:25:233::193` | `fd42:7447:25:233::134` | `184-187` | `190-191` |

同名端口直连，四条独立链路，四个不同 /64，不依赖交换机或默认路由。不使用公网示例地址 `2405::`，不使用 link-local 地址作为性能测试地址。

新增 `profiles/cx6_25g_ipv6.json`：以现有 `cx6_25g.json` 为完整基底，保留各端的 `iface/mac/expected_bdf/address/binding`。只在各端 port 对象增加 `ipv6_address`，并添加下列配置。下面是增量示意，不是可独立运行的完整 profile：

```json
{
  "cases": ["ipv6_tcp_uni"],
  "durations": {
    "ib_seconds": 86400,
    "ipv6_tcp_uni_seconds": 60
  },
  "case_parallel_streams": {
    "bond_mode2": 16,
    "bond_mode4": 16,
    "bond_mode6": 8,
    "ipv6_tcp_uni": 8
  },
  "ipv6": {
    "enabled": true,
    "mtu": 9000,
    "base_port": 24840,
    "ring": "max",
    "pause_rx": false,
    "pause_tx": false,
    "dad_timeout_seconds": 15,
    "require_mlxlink": true
  }
}
```

使用端口 24840–24843，运行时检查是否已占用。`ipv6_address` 带 `/64`；传给 iperf 的地址去掉前缀。禁止通过字符串拼接 `.1/.2` 推算 IPv6 地址，使用 `ipaddress.IPv6Interface` 解析校验。

不修改旧 profile 来默认开启 IPv6。旧 profile 没有 IPv6 配置时，旧 plan 与旧测试仍应可用；显式选择 IPv6 却缺配置时，直接报告具体缺失字段。

## 5. CLI、计划选择与排序

沿用现有命令形式；下面均为开发完成后的预期接口，本计划没有执行它们：

```bash
bash nic_stress.sh plan --mode formal --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh precheck --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh run --mode smoke --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh run --mode formal --profile profiles/cx6_25g_ipv6.json --case ipv6_tcp_uni
bash nic_stress.sh status --run /dev/shm/nic_stress_suite/controller/FORMAL_<timestamp>
```

选择顺序统一为：显式 CLI `--case` > profile 的 `cases` > 旧工具默认计划。`plan`、`precheck`、`run`、`completion.json` 必须基于同一个解析后的集合。拼错 case、空集合和配置未启用的 case 必须明确报错，不能静默跑别的项目。

全量计划启用 IPv6 时，排序为 IPv6 60 秒 → bond 各 6 小时 → IB 24 小时 → physical 48 小时；本次新 profile 的默认集合只有 IPv6，不能自动续跑后面的长测。smoke 仍按正式时长排序，但各项负载使用 30 秒。

复用现有前台输出，tmux 只负责保持终端，不另造后台服务或 Web UI。输出显示 case、四口速率、每口有效秒数、目标秒数、进程阶段和结果路径。

## 6. 单项执行流程

1. **计划与只读预检。** 核对目标锁、SN/MAC/BDF、四口存在和链路、CPU/内存节点、依赖及二进制能力。`precheck` 不添加地址、不改 ring/MTU、不启动 iperf；尚未创建的测试地址属于待准备事项，不能因此误报网卡不支持。
2. **先原子保存原状态。** 两端写入本 run 的 token、接口身份、admin 状态、MTU、IPv4/IPv6 地址、ring、pause，以及将要修改的接口级 IPv6 sysctl。每次修改记录意图、执行结果和读回值。
3. **仅准备四个测试口。** 设置 UP、MTU9000；按各端各口查询的能力设置最大 RX/TX ring；关闭 pause RX/TX。命令失败或读回不符属于 setup 问题，输出原因并恢复已经修改的部分。
4. **准备 IPv6 地址。** 如目标接口 `disable_ipv6=1`，只允许对该测试接口启用并记录恢复值；不改 `all/default`，不改管理口。添加本 run 的 IPv6 地址，等待 DAD 完成。`tentative` 超时或 `dadfailed` 要记录为配置失败，不能忽略，也不能默认 `nodad`。
5. **防火墙和连通检查。** 两端按接口所在 zone 添加有时效、仅来源对端 `/128` 和测试 TCP 端口的 runtime 规则；保留必要的 ICMPv6 邻居发现/PMTU。先完成必要放行，再检查 ping。不得全局停止、reload 或更改默认 zone；预先存在的规则不能在清理时删除。
6. **证明每条链路走对端。** 两端执行 IPv6 route get、显式源地址的 ping、`ip -6 neigh`；验证出接口与对端 MAC。MTU9000 用 `ping -6 -M do -s 8952` 做不分片连通检查，保存实际命令/退出码。不要只看 ping 通，就认为不是从管理链路绕行。
7. **启动两端监控。** 复用 `sar -n DEV 2`，保存接口计数和 BMC/内核日志基线，目标集合必须精确包含四个测试口。`mlxlink` 与 ethtool 输出按端口保存。
8. **启动四个 server 并验证监听。** 每口绑定自己的 IPv6 地址与独立端口；核对本次 PID、AF_INET6、本地地址和端口。已有其他进程占用端口时不杀它。
9. **启动四个 client。** 在 peer 的同一个 owned worker 中并发创建四个 client，每口 `-P 8`。复用实际 iperf2 版本支持的 `--txstart-time`；同步时间基于客户端时钟，等待 server 就绪后设置，不能用已过期的时间。禁止等一个口跑完 60 秒才启动下一个。
10. **完成有效负载。** 通过实际 iperf 样本时长确认每口跑满 30/60 秒；启动/配置/连接等待时间不能算入。四口少一个、流量提前退出或解析失败，不能报完整通过。
11. **收尾与恢复。** 先停本 run 的流量和监控，保存终态日志/计数，再按变更记录反向恢复。读回确认恢复结果。最后将两端 raw evidence 收回控制器，写 transfer manifest 和结果。

### IPv6 流量命令模板

port1 的预期核心命令如下；实际由参数数组构造，不能拼入密码或未经校验的 shell 文本：

```bash
# DUT/server
numactl --physcpubind=4-7 --membind=0 /root/ops_scripts_20261106_nic_stress/bin/iperf2 -s -V -B fd42:7447:25:230::193 -p 24840 -w 512k -i 2 -f g

# Peer/client; the controller starts all four ports concurrently
numactl --physcpubind=4-7 --membind=0 /root/ops_scripts_20261106_nic_stress/bin/iperf2 -c fd42:7447:25:230::193 -V -B fd42:7447:25:230::134 -p 24840 -w 512k -i 2 -t 60 -P 8 -f g --sum-only
```

`--txstart-time` 由控制器在 server 就绪后动态添加，不能在配置文件中固化时间戳。`-w 512k` 是 socket window，不是线上报文大小。使用随包的 **iperf2**；不要换成 iperf3，二者 `-V` 的含义和输出不同。

## 7. NUMA、IRQ 与机器上其他测试

直接复用 `bound_argv()`、`affinity` 与既有 CPU/内存配置。核对在线核、允许的内存节点及 SMT sibling；结果记录实际生效的 `Cpus_allowed_list/Mems_allowed_list` 或等价证据。

本次不新增 IRQ 控制框架，继承 suite 的可选 IRQ 能力，缺省 `tune.irq=false`。预留 IRQ 核池不代表 IRQ 已经迁移。启用时必须仅匹配这四个 BDF 的数据队列 IRQ，核对实际 affinity，且不能与应用核及其 SMT sibling 重叠。irqbalance 会覆盖配置且没有针对目标 IRQ 的可验证排除机制时，报告“IRQ 调优未应用/未稳定”，不要声称隔离成功，也不要因此停止普通 IPv6 流量测试。

保留用户明确要求：不恢复或新增硬盘保护器，不采集/判定磁盘吞吐，不以 fio 或 Linkreset 存在为停测条件。复用模块时检查是否夹带这些旧逻辑。其他存储测试进程、存储 IRQ、OFED、内核、watchdog、全局网络服务不得改动；不增加磁盘测试负载。

## 8. 恢复、异常与续接

新增 `lib/ipv6.py` 的公开 action 建议为 `precheck/prepare/verify/collect/restore`，内部 helper 不能经 remote agent 直接调用。状态文件放在本 run 的远端目录，而不是源码目录。

恢复至少覆盖：本次新建的 IPv6 地址、MTU、ring、pause、接口级 IPv6 enable 状态、admin 状态、runtime 防火墙规则，以及本次确实修改过的可选 IRQ/队列配置。保留原 IPv4、原 IPv6、原路由和预存规则；复用的已有测试地址要标记 `created=false`，清理时不能删除。

`prepare` 在任一步失败时，控制器 finally 必须对两端执行幂等恢复，包括“一端成功、另一端失败”。restore 重复执行应成功或报告已恢复；不能把 state 文件不存在一概当成所有修改都恢复好了。读取与恢复均校验 token、SN 和接口身份。

INT/TERM 复用已有清理路径；SIGKILL、掉电或双端 SSH 中断不能保证自动执行 finally，要真实标记 `restoration_verified=false/unknown` 并保留仍可获取的恢复状态。当前 `/dev/shm` 是易失存储，重启/掉电可能使其记录丢失；恢复入口只对仍有有效状态记录的 run 工作，不承诺跨重启自动恢复，不在本轮增加开机恢复服务。为本项补充一个最小恢复入口：

```bash
bash nic_stress.sh restore --run /dev/shm/nic_stress_suite/controller/<run_id> --case ipv6_tcp_uni
```

该入口只针对 run 中已记录的两个端点与本次修改，不允许凭进程名清理。恢复前先验证本 run 的 worker 是否仍活动；若活动，报告正在运行，避免手动 restore 破坏负载。控制器自己的 finally 则先有序停止本 run 的 worker 再恢复。

现有 `resume` 若遇仍运行的 IPv6 worker，只续接状态，不重新配置或再次启动。已中断的 60 秒不能拼接成一次完整结果，重试另建 token。新增代码后，不强行绕过旧 run 的 package/profile hash 校验，不编辑历史 manifest 来伪装可续接。

## 9. 结果结构与判定

沿用目录：

```text
/dev/shm/nic_stress_suite/controller/<run_id>/
  manifest.json
  summary.json
  summary.csv
  completion.json
  ipv6_tcp_uni/
    before.json
    ipv6_setup.json
    ipv6_verified.json
    connectivity.json
    firewall.json
    monitor_started.json
    progress.json
    after.json
    cleanup.json
    result.json
    case_steps.json
    dut_raw.zip
    peer_raw.zip
    dut_transfer_manifest.json
    peer_transfer_manifest.json
```

远端每端原始日志仍放 `/dev/shm/nic_stress_suite/runs/<run_id>/ipv6_tcp_uni/<role>/`，归档必须包含四口 iperf 完整日志、sar、ethtool、mlxlink、地址/路由/邻居、配置前后值和恢复记录。

`result.json` 产生四条端口结果，保留旧字段；新增明确的 IPv6 上下文：`address_family=6`、`protocol=TCP`、`direction=peer_to_dut`、接口/BDF/MAC、两端地址、MTU、streams、有效时长、平均/最低 Gb/s、门槛、退出码、证据缺项和恢复结果。每条均映射 R65–R73。

`case_steps.json` 记录 R65–R73 各步骤状态及证据路径，不能拿“四口带宽正常”自动替代 ring/pause/NUMA/mlxlink 等步骤。

判定规则：

- 每口正式 60 秒、有效样本覆盖完整、退出正常、证据完整，才有资格 PASS；smoke 只能是 `SMOKE_PASS`。
- 优先复用现有累计样本统计，正确识别 `[SUM]`/`[SUM-N]`；同一时间窗不能把 SUM 和 8 条 stream 重复相加，不能把最后一条全程汇总再次计入。
- 字节/比特、Mbit/Gbit、sar kB/s 的单位明确。保留零速率与低带宽区间，不能删除零值后再算平均；延续现有低区间复核规则，不趁本次开发更改旧用例阈值。
- 逐口比较门槛，管理口流量不进入任何网卡通过判定；缺失计数或采集失败不视为零错误。
- 双端原始证据、四口结果、恢复记录缺失时，不能自动 PASS；配置或工具缺失记具体原因，不能据此推断网卡硬件失败。
- `mlxlink` 是本用例要求的取证内容；缺失/运行失败应记录命令与原因，不可伪造成功或静默跳过后仍称完整覆盖。不要为它重装 OFED 或重启其他测试。
- 自动原始状态与用户最终 P 判定分开保存；不改写历史人工 P，不将所有非空结果在解析器中硬编码为 PASS。
- `completion.json` 记录解析后的请求集合、预期端口数、实际结果数及是否全部完成。单跑 IPv6 只能代表这一个选择集完成，不能声称全部网卡资格用例完成。兼容保留旧字段。

工具不直接写 Windows Excel。本次开发和冒烟不回填正式 P。正式项实际完成后，再由现有本机归档/Excel 工具按原工作簿 R65–R73 同步，保存后读回；历史结果不改写。

## 10. 需要修改和增加的文件

| 文件 | 具体工作 |
|---|---|
| `controller.py` | case 注册/时长、统一 case 选择、新项 targets/argv、IPv6 预检与准备、case 分支清理、四口结果、最小 restore action |
| `lib/ipv6.py`（新增） | IPv6 配置校验、状态保存、MTU/ring/pause/地址准备、DAD/路由/NDP/jumbo 检查、mlxlink 取证、幂等恢复 |
| `lib/common.py` | 防火墙请求可带地址族，旧默认不变；必要的通用小 helper，不大改旧 IPv4 准备/恢复 |
| `remote_agent.py` | 允许新的 IPv6 action 模块 |
| `profiles/cx6_25g_ipv6.json`（新增） | 全量无密码配置，四口新 ULA、60 秒、8 流、只选 IPv6 |
| `tests/test_ipv6.py`（新增） | 地址/流程/恢复/错误路径的离线 mock 验证 |
| `tests/test_controller.py`、必要的已有测试 | case 选择、兼容计划、命令和逐口判定的有效回归 |
| `README.md`、`README_中文.md`、`WORKFLOW.md` | 范围、依赖、拓扑、命令、时长、结果与恢复方式；不写本次运行进度 |
| `VERSION`、`MANIFEST.sha256` | 正确更新版本和所有交付文件哈希；manifest 中版本与 VERSION 一致 |

除已证实的兼容问题外，不重写 `traffic`、`affinity`、`bonding`、`monitoring`。如果只实现 IPv6 就需要大量修改这些模块，先收敛设计，而不是加一个新框架。

## 11. 依赖与能力检查

继承 README 的 Linux/root、Bash、Python 3.8+ 标准库、OpenSSH/可选 sshpass、numactl、iproute2、ethtool、sysstat、util-linux、coreutils、systemd、ipmitool；IPv6 项增加明确检查 iputils 的 `ping -6/-M`、IPv6 内核能力及 MFT 的 `mlxlink`。

两端 iperf2 必须验证实际二进制路径、版本和 `-V/-B/-P/--sum-only/--txstart-time` 能力，记录哈希。不因新版网上手册写有选项就假定随包二进制具备。缺失工具输出具体名称和用途，不能自动 yum/pip 升级、替换系统 iperf 或改 OFED。

IPv6 单项不应要求网卡 RDMA 工具就绪才能运行；依赖检查按已选择 case 执行。认证沿用 `PEER_PASS`/SSH key；密码不能进入 argv、JSON、控制台、Excel、配置或交接文档。现有 transport 的 `sshpass -e` 可复用。

## 12. Luna 的开发顺序与验收

### 第一步：注册与配置，先跑通离线 plan

增加 case、完整新 profile、case 选择统一逻辑。离线检查新 profile 只安排 IPv6 60 秒；旧 profile 与既有 plan 测试不变。输出正确目标数、IPv6 地址和 22.5G 门槛。此时不要连接服务器启动负载。

### 第二步：IPv6 配置和恢复

实现 `lib/ipv6.py`，先用 mock 验证 prepare/verify/restore。关键是“保存状态后修改、失败能恢复、重复恢复不删原有配置”。完成 remote action 接入。

### 第三步：接入流量、监控和取证

复用现有四口 worker，生成双端 `-V -B` 命令，检查 server 监听，接入 sar、mlxlink、结果和 finally。实现本项的恢复入口。不要仅做一个能 ping6 的脚本就交付。

### 第四步：一次有针对性的回归

至少验证下列情形，不堆砌只对照实现的无效测试：

| 情形 | 应证明的结果 |
|---|---|
| 旧 profile 无 IPv6 配置 | 六类旧计划及 argv 不变 |
| 新 profile / 显式选 IPv6 / 混合选 case | 选择准确、短项先排、无意外长测 |
| 同前缀四口、错误 IPv6、重复地址、管理口混入 | 在修改网络前报告配置错误 |
| 原 IPv4/非冲突 IPv6/已有相同测试地址 | 保留原配置，已有地址不会被误删 |
| 第二端 prepare 失败、DAD 失败、ring/pause 读回不符 | 保留失败原因并恢复两端已完成的修改 |
| firewalld 启用/禁用、已有相同规则 | IPv6 规则正确；只删除本次新增规则 |
| 四口 IPv6 argv / 监听 | 所有 server/client 有 IPv6、源绑定、正确 NUMA 和端口 |
| 一口低于门槛，其他三口很高 | 总带宽不能掩盖低口；结果四行完整 |
| SUM 与 stream/最后汇总同存、零速率/空输出 | 不重复计数、不丢零值、空值不变 PASS |
| 中断、租约失效、重复 restore、陈旧 PID | 只清理本次进程，恢复可追溯，不能伤及别的测试 |
| ethtool/sar/mlxlink/原始 ZIP 缺失或传输失败 | 不宣称正式完整通过，指出缺失项 |

使用现有 `unittest`，在兼容的 Linux 空闲环境跑受影响的离线测试和已有回归。Windows 上因 `fcntl` 被 skip 不等于 Linux 控制器验证通过。不要在运行存储测试的机器上运行会制造 CPU/磁盘负载的综合验证。

### 第五步：真实冒烟与正式运行边界

用户当前只要求计划，尚未授权本新功能自动开跑。Luna 完成实现与离线验证后，交付可复核的代码、配置和验证证据。真实服务器冒烟及正式启动按用户之后的执行指令安排，不沿用旧 bond/IB 压力的启动授权自动运行新项目。

获得执行指令后，先双端只读预检，再做四口 30 秒 smoke。必须看到四口真实速率、两端原始日志、正确 IPv6 sockets 和恢复读回，才称实机冒烟验证通过。只跑一次成功冒烟即可，不为“保险”重复长测。正式运行使用同版、同配置的 60 秒负载；出现确定的 setup 问题，先修好再跑，不将其记成网卡不支持。

## 13. 归档与交付

开发在工作区 `nic_stress_suite` 中进行，不在 `%TEMP%` 放正式工具源码；临时验证脚本或凭据仍按既有规程放临时目录。修改前保留基线副本/哈希，避免覆盖用户已有工作；本计划不要求提交或 push GitHub。

开发完成后，更新用户指定的干净工具目录：

```text
C:\Users\Prz1y\Documents\GitHub\telcom-qual-scipt\NIC\20261106_nic_stress_suite
```

保留该目录已有内容，并同步新增模块、测试、新 profile、中英文 README、WORKFLOW、VERSION、哈希清单。现有 `hardware_inventory.json` 等工具资产保留。另提供带 CPU-NIC 标识的新版完整工具 ZIP，建议命名 `Hygon_7447N-ConnectX-6_Lx_25GE_nic_stress_suite_<version>.zip`。

干净工具归档只包含工具源码、随包依赖/许可证、测试代码、配置和文档；不包含 result/progress/运行状态 JSON、日志、截图、Excel、验证输出、`__pycache__` 或凭据。验证结果放 `D:\working2\9月\zcode work space\` 的独立带日期目录。

真实正式结果日后归到项目用例目录 `IPV6多口单向带宽测试TCP/<run_id>/`，包含双端 raw、结果、命令、时间、退出码及 SHA-256 清单。正式结果与 smoke/失败尝试分开；原始失败证据保留可追溯，不混入正式成功包。

Luna 最后应交付：修改文件与用途、验证命令及真实结果、新 profile、可复制的单项命令、依赖、拓扑与结果路径、已完成/尚未实机验证的明确边界，以及干净归档的 SHA-256 验证结果。

## 14. 可直接交给 Luna 的执行要求

请先完整阅读本文件和项目/上级 AGENTS.md，然后在现有 `nic_stress_suite` 中实现 `ipv6_tcp_uni`，按第 12 节顺序开发。沿用现有框架，以完成 Excel R65–R73 为唯一新增用例。不要开发另一套 runner，不要扩展 IPv6 UDP/双向/包长矩阵，不要改旧压力用例判据，不要引入硬盘保护器或状态文件归档。

本轮执行开发、离线验证与干净归档同步。真实服务器冒烟/正式运行等待用户后续执行指令；不要主动发起子智能体、长测或 GitHub push。遇到常规可逆实现选择自行处理，遇到事实缺项先查已有文件；不重复索要现有配置，也不虚构实机通过。

## 15. 技术参考

- 本地 case sheet R65–R73 是用例来源；R74–R90 是另一组以太性能项目，本轮不混入。
- iperf2 官方手册：IPv6 `-V`、源地址 `-B`、并发 `-P` 和同步发流选项。实现时以实际随包版本能力为准：<https://iperf2.sourceforge.io/iperf-manpage.html>。
- netperf 官方文档表明底层工具有 IPv6 支持；这不代表旧项目脚本已配置该功能：<https://github.com/HewlettPackard/netperf/blob/master/doc/netperf.txt>。
