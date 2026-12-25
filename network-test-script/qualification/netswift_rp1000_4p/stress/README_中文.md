# RP1000 网卡压力测试工具中文说明

本目录是面向 Net-Swift RP1000 10GbE SFP+（`txgbe` 驱动）的两机前台压测与 IPv6 验收套件，版本 `0.2.3`（见 [VERSION](VERSION)）。原说明曾沿用 CX6 25GE 归档文本，现已按当前目录实际文件同步；执行步骤概述见 [WORKFLOW.md](WORKFLOW.md)。

## 目录内容与缺失说明

- [nic_stress.sh](nic_stress.sh)：调用 [controller.py](controller.py) 的入口脚本。
- [rp1000_controller.py](rp1000_controller.py)：RP1000 专用封装，覆盖 `ipv6_tcp_uni` 目标地址映射（校验 `expected_ipv6_port_count`），并在 `review_evidence` 中排除 BMC SEL 缺失报错（OS-only 范围）、检查 `txgbe`/`ens4f`/`ens21f`/`NETDEV WATCHDOG` 内核日志关键字。
- [remote_agent.py](remote_agent.py) 与 [lib/](lib/README.md)：对端执行代理与公共模块（含 `lib/ipv6.py`）。
- [bin/multi_ip_iperf2.py](bin/README.md)：多 IP `iperf2` 并发聚合辅助脚本。
- [profiles/](profiles/README.md)：10 个 RP1000 物理口、bond、短测探针与 IPv6 JSON 配置文件。

本目录**不包含**原 CX6 归档中的 `profiles/cx6_25g.json`、`profiles/cx6_25g_ipv6.json`、`bin/iperf2`、`vendor/`、`tests/`、`hardware_inventory.json`、`MANIFEST.sha256`。

> **重要提示**：`controller.py` 中 `--profile` 的默认值仍为 `profiles/cx6_25g.json`（本目录不存在），运行时**必须**显式传入 `--profile profiles/<配置文件>.json`。

## 依赖与运行条件

| 位置 | 依赖 | 用途 |
| --- | --- | --- |
| 两端 | Linux、Bash、Python 3.8+ | root、`/proc`、`/sys`、`fcntl`；仅使用 Python 标准库。 |
| 两端 | `iproute2`、`ethtool`、`numactl`、`sysstat`、`util-linux`、`coreutils` | 接口/bond 配置、`ss`、网卡计数、CPU/NUMA 绑定、`sar -n DEV 2`、`taskset`、`stdbuf`。 |
| 两端 | `iperf2` | 外部二进制（路径由 profile 的 `iperf_binary` 指定），需支持 `--sum-only` 与 `--txstart-time`。 |
| 两端 | `systemd`（`systemctl`、`journalctl`） | 服务检查与测试窗口内核日志采集。 |
| 按用例 | `perftest`（`ib_write_bw`）、`iputils`（`ping -6 -M do`）、MFT（`mlxlink`）、`nftables`、`firewall-cmd`、`ipmitool` | 分别用于 IB、IPv6、受限 firewalld 规则及 BMC SEL 采集。 |
| 主控端 | OpenSSH client（密码认证时加 `sshpass`，通过环境变量 `PEER_PASS` 传入） | 双机协同，不在配置文件中保存密码。 |

## 拓扑与配置文件

实际管理 IP、测试子网、SN、MAC、BDF、CPU/NUMA 绑定和 `iperf_binary` 均以所选 JSON profile 为准，请勿直接复用其他机器的地址（示例以 `<dut-mgmt-ip>` / `<peer-mgmt-ip>` 占位）。各 profile 用途如下：

- [rp1000_10g.json](profiles/rp1000_10g.json)：2 口 `physical`（10G，门槛 90%，`smoke_seconds=30`）。
- [os_short_10g.json](profiles/os_short_10g.json)：2 口 `physical` 短探针（OS-only，`smoke_seconds=10`）。
- [short_power_10g.json](profiles/short_power_10g.json)：2 口 `physical` 功耗短探针（`smoke_seconds=10`）。
- [rp1000_4p_bond.json](profiles/rp1000_4p_bond.json)：4 口 bond 压力配置（未固定 `cases`，可用 `--case` 选择）。
- [four_port_IPV6_4P_20261203.json](profiles/four_port_IPV6_4P_20261203.json) 及带时间戳后缀的 4 个变体（`0903`/`0904`/`0906`/`0910`）：4 口 `ipv6_tcp_uni`（MTU 9000，`socket_window="auto"`，正式 60 秒，冒烟 30 秒，`scoped_firewall=true`）。
- [four_port_IPV6_4P_20261203_FW_OFF.json](profiles/four_port_IPV6_4P_20261203_FW_OFF.json)：同上，但 `scoped_firewall=false`。

## 运行方式

在 DUT 已有 `tmux` 终端中进入本目录执行：

```bash
# 标准入口（务必显式指定 --profile）
bash nic_stress.sh plan --mode formal --profile profiles/rp1000_10g.json
bash nic_stress.sh precheck --profile profiles/rp1000_10g.json
bash nic_stress.sh run --mode smoke --profile profiles/rp1000_10g.json
bash nic_stress.sh run --mode formal --profile profiles/rp1000_10g.json
bash nic_stress.sh restore --run <run-dir> --profile profiles/four_port_IPV6_4P_20261203.json --case ipv6_tcp_uni

# RP1000 IPv6 / OS-only 专用封装入口
python3 -u rp1000_controller.py plan --mode formal --profile profiles/four_port_IPV6_4P_20261203.json
python3 -u rp1000_controller.py run --mode smoke --profile profiles/four_port_IPV6_4P_20261203.json --case ipv6_tcp_uni
```

`controller.py` 支持动作：`plan`、`precheck`、`run`、`status`、`resume`、`tune`、`restore`；参数包括 `--profile`、`--mode {smoke,formal}`、`--case`（可重复：`bond_mode1`、`bond_mode2`、`bond_mode4`、`bond_mode6`、`ib`、`physical`、`ipv6_tcp_uni`）、`--output`（默认 `/dev/shm/nic_stress_suite/controller`）、`--run`、`--streams`、`--resume-token`。

## 结果输出

- 主控汇总：`/dev/shm/nic_stress_suite/controller/<run_id>/`（可用 `--output` 覆盖），包含 `manifest.json`、两端 inventory、`summary.csv`/`summary.json`、`completion.json`、各用例 `result.json`、`cleanup.json`、`dut_raw.zip`/`peer_raw.zip` 及 SHA-256 清单。
- 两端 worker 原始目录：`/dev/shm/nic_stress_suite/runs/<run_id>/<case>/{dut,peer}/`。
- `/dev/shm` 为内存盘，重启会丢失；测试完成后请及时收集两端完整目录。
