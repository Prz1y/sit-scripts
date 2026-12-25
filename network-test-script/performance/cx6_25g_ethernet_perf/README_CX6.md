# CX6 25GbE 多口以太网性能测试

平台：Hygon C86-4G/H（OPN:7447N）CPU，Mellanox MT2894 ConnectX-6 Lx 25GbE 网卡（`15b3:101f`）。此工具为独立 CX6 适配副本，原 RP1000 基线脚本保存在 [nic_perf_test.sh](../../qualification/nic_qual_scripts/ethernet_perf/nic_perf_test.sh)。

## 测试矩阵和判定

四个物理口同时执行，MTU 为 1500、9000：

- TCP 单向、双向：32768、65536、131072、262144、524288、1048576、2097152 B。
- UDP 单向、双向：2048、4096、8192、16384、32768、65507 B。最后一个是 IPv4 单个 UDP 数据报的有效最大载荷，对应表中的约 64 KiB 请求；大包保留 IP 分片，不按 MTU 缩小包长。
- `TCP_RR`：每口 1 B 请求/响应，各 MTU 30 秒（`RR_DURATION=30`；`smoke`/`dryrun` 下为 3 秒）；保存工具能提供的延时统计。工具未输出的字段记为 `NA`，用例未指定的数值门槛不自行添加。

正式 STREAM 每种包长运行 30 秒；冒烟由 `SMOKE_DURATION` 配置（默认 30 秒）。每物理口、每个要求的方向，接收端 netperf 带宽和两端 `sar` 固定测量窗口的平均带宽均须至少 22500 Mbps（`NOMINAL_MBPS=25000`、`PASS_RATIO=90`）。UDP 还要求发送/接收计数一致、无发送错误、所有流正常退出。两端目标网口错误/丢弃计数、系统日志（优先 `/var/log/messages`，回退 `/var/log/syslog`）、BMC SEL 一并保存。`sar` 的 kB/s 按 1024 字节换算；窗口预先指定（`MEASURE_WARMUP=2`、`MEASURE_TAIL=1`），保留窗口内全部完整采样，不筛除低速点。

## 依赖

两端以 root 运行，安装以下依赖：

- Bash 4+、Python 3.8+（仅标准库）。
- netperf/netserver 2.7.0；`paced` 构建用于 TCP、延时及监听服务，`classic` 构建可由 `UDP_NETPERF_BIN_DIR` 指定，用于经典 `UDP_STREAM`。
- `numactl`；`sysstat`（`sar`、`mpstat`）；`iproute`/`iproute2`（`ip`、`ss`、`tc`，含网络命名空间和 `fq` qdisc）；`ethtool`。
- `ipmitool`、`dmidecode`、`pciutils`（`lspci`）。
- OpenSSH 客户端和服务端；客户端 `sshpass`；`tmux` 用于持久终端。
- `awk`、`grep`、`sed`、`find`、`tar`、`gzip`、coreutils（`timeout`、`sha256sum` 等）、procps、systemd 工具。
- 脚本缺依赖提示同时给出 `apt-get`、`dnf`、`yum` 命令。
- 使用临时防火墙规则时需要 `nft`；已有 `firewalld` 的系统需要 `firewall-cmd`。
- 编译 netperf 时额外需要 `gcc`、`make`；Linux 内核需支持所选子接口类型（IPvlan L2 或 macvlan passthru）、network namespaces、`ntuple` 接收流规则和 `fq`。

`build_netperf.sh <source-tar-gz> <install-root>` 从官方原始 2.7.0 源码构建 `paced`/`classic` 两种版本（`BUILD_JOBS` 默认 `4`），保留编译日志并校验源码 SHA256（`4569bafa4cca3d548eb96a486755af40bd9ceb6ab7c6abd81cc6aa4875007c4e`）；不修改上游源码。来源：[netperf 2.7.0](https://github.com/HewlettPackard/netperf/tree/netperf-2.7.0)。

## 配置和调优

`NIC_PERF_CONFIG` 指定 Bash 配置文件（默认同目录 `cx6_25g.conf`）。配置记录机器序列号、CPU/网卡名称、管理地址、四口拓扑、速率、包长、时长、流数、监听端口、NUMA 内存节点，以及客户端/服务端/IRQ 的 CPU 集。应用 CPU 与 IRQ 按物理核心区分，SMT 兄弟也不得分给不同角色；根据实际 `lscpu` 拓扑调整，不能照抄到其他平台。仅在对应核心空闲时使用此配置。

`PORT_APP_CPUS`/`PORT_NETPERF_NODE` 控制发送进程；`PORT_SERVER_CPUS`/`PORT_NETSERVER_NODE` 控制接收进程。`PORT_IRQ_CPUS` 控制网卡中断，每个向量逐个分配到一个 CPU，并记录 `effective_affinity`。`ENABLE_RPS`、`PORT_RPS_CPUS`、`RPS_PER_QUEUE` 控制可选的协议处理转交；`UDP_DATA_PORT_BASE` 固定每流的独立 UDP 数据端口；`UDP_SEND_BUFFER` 控制发送 socket 缓冲区；`UDP_TARGET_MBPS`、`UDP_PACING_METHOD`、`UDP_BURST_BYTES` 控制发包节奏，验收门槛独立计算。

`ISOLATE_PORT_NETNS=1` 时，每口创建独立的子接口和临时网络命名空间，隔离 IP 分片重组资源；物理接口留在原命名空间，`sar`/`ethtool` 仍采集真实物理口。测试新增的 IPv4 地址进入对应子接口，四口照常同时收发。`NETNS_PREFIX` 指定名称前缀，名称已存在时退出，结束时只删除本次创建的资源。每个命名空间的 SNMP 前后计数保存在 worker 结果中。

## 拓扑和运行

管理口（示例以占位符表示，实际值请在配置文件中核对与修改）：本端 `<local-mgmt-ip>`，对端 `<peer-mgmt-ip>`。四条独立数据链路的接口名与测试网段由 `PORT_LIST`、`LOCAL_IP_SUFFIX`、`PEER_IP_SUFFIX` 配置，默认配置中对应四条 `192.168.<subnet>.0/24`（子网号 `230`–`233`）点对点链路。

每口的多流源地址别名由 `UDP_LOCAL_FIRST`、`UDP_PEER_FIRST`、`UDP_FANOUT`、`UDP_ALIAS_STRIDE` 配置；硬件接收规则将不同源地址分配到 `RX_STEERING_QUEUES` 个队列。

将工具和配置部署到两端同一路径，构建的程序路径与配置一致。在本端已有 `tmux` 终端内前台运行：

```bash
cd <deploy-dir>
read -rsp 'Peer root password: ' SSHPASS; export SSHPASS; echo
export NIC_PERF_CONFIG="$PWD/cx6_25g.conf"
bash ./nic_perf_test_cx6.sh auto
unset SSHPASS
```

凭据仅通过 `SSHPASS` 传递（`cx6_25g.conf` 首行注释仍写有 `PEER_PASS`，但实际脚本检查 `SSHPASS`）。

支持 `auto`、`smoke`、`dryrun`（`smoke` 别名）、`all`、`tcp_uni`、`udp_uni`、`tcp_bi`、`udp_bi`、`latency`、`logcheck`、`failed`、`probe`；`auto` 先冒烟，通过后再执行全矩阵。`failed` 选择 UDP 单向、TCP 双向、UDP 双向和日志检查；`probe` 通过 `PROBE_PROTOCOL`（默认 `UDP_STREAM`）和 `PROBE_MTU`（默认 `9000`）执行单组双向验证。`NIC_PERF_SKIP_CASES` 接受如 `TCP_BI:9000` 的空格分隔项，用于复用已有完整证据；跳过不会伪造新的结果行，汇总覆盖率必须结合保留的原始结果核对。

## 输出和恢复

两端日志根目录由 `LOG_ROOT`、`REMOTE_LOG_ROOT` 配置，默认 `/dev/shm/cx6_nic_perf/nic_perf_logs_<timestamp>/`。tmpfs 内容重启会丢失，测试完成后应收集两端完整目录。

- `configuration`：本次脚本、worker、`tune_environment.py`、配置副本及 SHA256。
- `00_PREP`：硬件、CPU/IRQ、地址、MTU、ring、sysctl、防火墙、邻居、qdisc/接收规则、命名空间配置及恢复读回。
- 按阶段/MTU/group 的目录：每流完整命令、原始输出、退出码、开始/结束时间、worker JSON、发送/接收/丢失计数，以及两端 `sar`/`mpstat` 原始日志和固定窗口计算结果。
- `nic_perf_detail.csv`、`测试数据报告.csv`、`result_summary.log`：逐方向结果和汇总报告。
- `11_LOGCHECK`：两端 `ethtool`、`dmesg`、系统日志、BMC SEL 前后记录与增量检查。

脚本对专用数据口临时设置地址、MTU、ring、IRQ、可选 RPS/硬件接收规则/qdisc、邻居项、socket/分片参数和测试流量防火墙规则；退出和中断时依据快照恢复，保留读回证据。日志写入 tmpfs。工具归档仅放源码、配置、文档及构建材料，运行结果在项目用例目录单独归档。

## 按流和协议调整

`TCP_FANOUT=1` 时，TCP 数据流也使用源地址别名和硬件 L3 接收队列规则。`TCP_BI_STREAMS_BY_MTU` 可分别指定双向 TCP 在不同 MTU 下的连接数，例如 `[1500]=32`；未设置的 MTU 沿用 `TCP_STREAMS`/`TCP_REVERSE_STREAMS`。`UDP_STREAMS_BY_SIZE` 优先匹配 `MTU:包长`，再匹配包长，例如 `[1500:2048]=64`。`UDP_FANOUT` 必须覆盖实际流数，两个端点的地址段不得重叠或覆盖对端基础地址。

`UDP_DATA_PORT_BASE` 使每流使用独立数据端口：本端为基数加流序号，对端为基数加 1000 再加流序号。`UDP_SEND_BUFFER` 控制发送 socket 缓冲区。`QDISC_STRICT_UDP=1` 使用逐包限速；每次协议/MTU 切换显式配置 `fq` 的额度和计时参数，TCP 阶段恢复其正常参数。`UDP_TARGET_MBPS` 是发包侧调优上限，验收门槛始终由 `NOMINAL_MBPS` 和 `PASS_RATIO` 独立计算。

`NIC_PERF_SKIP_SAMPLES` 可按 `UDP_BI:1500:2048` 这类键复用完整样本；所有跳过样本都必须有保留的原始证据。最终矩阵应核对所有原始包长、MTU、四个物理口和要求的方向，不能用跳过项代替测量。

`PORT_NAMESPACE_LINK_TYPE` 可选 `ipvlan`（默认）或 `macvlan`。`macvlan` 使用 passthru 模式并校验子接口保留物理口 MAC，使报文的 socket 元数据可传递到物理口 `fq`；每个待测物理口只能由本次工具独占使用。创建前保存物理口 MAC 和 promiscuity，删除子接口后读回校验两者恢复。物理口仍留在根网络命名空间，带宽和错误计数继续取自真实物理口。

`ENABLE_CUSTOM_XPS=1` 会调用 `tune_environment.py xps`（需 `CX6_TUNING_STATE_DIR`）；`PROFILE_PERF=1` 会按 `PERF_CPUS` 附加 `perf record` 采样。

## 平台配置资料

[Hygon 7447N - ConnectX-6 Lx 25GE 调优记录](../../../telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/docs/Hygon_7447N_ConnectX6_Lx_25GE_调优记录.md)记录该平台的 CPU/NUMA 拓扑、按角色绑核、网络参数、结果解析修复和参考资料适用范围。[profiles/](profiles/README.md) 保留按用途区分的原始配置；部分配置只选择特定 UDP 包长，运行完整矩阵使用 `cx6_25g.conf`。参数含义、配置对应的证据以及复用限制见调优记录。
