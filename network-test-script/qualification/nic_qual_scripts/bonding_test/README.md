# 绑定功能测试脚本说明

## 1. 用途

NIC Bonding 功能验证：bond 创建、配置、连通性（`ping`）、带宽（`iperf3`）、解绑，覆盖 6 种绑定模式 + 同卡/跨卡两种拓扑：

- **Same-NIC**：`bond6`（如 `ens6f0` + `ens6f1`）
- **Cross-NIC**：`bond56`（如 `ens5f0` + `ens6f0`）

## 2. 脚本清单

当前目录包含以下 5 个脚本（历史说明中曾提到的 `collect_evidence.py`、`collect_evidence_v2.py` 未在本目录保留）：

| 脚本 | 运行位置 | 作用 |
| --- | --- | --- |
| [bond_test.py](bond_test.py) | WSL（本地，调用 `wsl -d Debian --`） | 双端编排版：Same-NIC mode `0`/`1`/`2`/`4`/`5`/`6` + Cross-NIC mode `0`/`1`/`4`，自动出报告 |
| [bond_test_71.sh](bond_test_71.sh) | 客户端主机 | 服务器端独立运行版：同卡 6 模式 + 跨卡 3 模式全流程 |
| [bond_test_169.sh](bond_test_169.sh) | 对端主机（服务端） | 与客户端脚本配套（配置 bond 并启动 `iperf3` server） |
| [run_on_71.sh](run_on_71.sh) | 客户端主机 | 客户端主控 + SSH 协调对端：Same-NIC `0`/`1`/`2`/`4`/`5`/`6` + Cross-NIC `0`/`1`/`4` |
| [sync_bond_test.sh](sync_bond_test.sh) | WSL（本地） | 双端同步编排版（含 `cleanup_all` 深度清理） |

## 3. 使用方法

### 3.1 前置条件与环境变量

- 双端需安装：`nmcli`、`iproute2`（`ip`）、`iperf3`、`ping`；编排端需 `sshpass`（Python 脚本通过 `wsl -d Debian --` 调用）。
- 所有远程编排脚本均**不再内嵌密码**，需通过环境变量传入：
  - `SSHPASS`：**必填**（`bond_test.py`、`run_on_71.sh`、`sync_bond_test.sh`）
  - `CLIENT_HOST` / `PEER_HOST`：可选覆盖目标主机地址（脚本内为示例占位地址）
  - `BOND_OUTDIR`（`bond_test.py` 默认 `./bond_test_reports`）/ `OUTDIR`（`sync_bond_test.sh` 默认 `./bond_test_reports`）

### 3.2 执行

```bash
export SSHPASS='<peer-ssh-password>'
export CLIENT_HOST='<client-ip>'
export PEER_HOST='<peer-ip>'

# 方式 1：客户端直接跑（自动 SSH 协调对端）
bash run_on_71.sh

# 方式 2：双端分别部署同步执行
#   对端: sudo bash bond_test_169.sh
#   客户端: sudo bash bond_test_71.sh

# 方式 3：WSL 本地编排
python3 bond_test.py
bash sync_bond_test.sh
unset SSHPASS
```

### 3.3 输出

- 主机侧：`/root/bond_test_results/summary_<时间戳>.txt`（`bond_test_71.sh` / `bond_test_169.sh`）、`/root/bond_test_final.log`（`run_on_71.sh`）
- 编排端：`./bond_test_reports/test_report_<时间戳>.txt`（`bond_test.py` / `sync_bond_test.sh`，可通过 `BOND_OUTDIR` / `OUTDIR` 覆盖）

## 4. 判据与说明

- bond 创建成功（`/proc/net/bonding/<bond>` 模式与 MII 状态正确）、`ping` 丢包率 0%、`iperf3` 带宽达标、解绑恢复正常。
- 直连场景下 `mode 4`（802.3ad/LACP）需交换机侧配置 LAG，直连无对端 LACP 时预期不建立聚合。
- 物理插拔 failover 与跨卡绑定需按实际可用链路确认测试端口后再执行。
