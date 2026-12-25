# 绑定功能测试脚本说明

> 对应测试目录：`D:\working2\7月\天翼云网卡\测试\绑定功能测试\`
> 相关文档：`网卡绑定功能测试报告.md`（2026-07-30）、`需求验证结果.md`、`test_report_*.txt`
> 相关压测：`测试/绑定网口压力测试/summary_report.txt`（mode1/2/4 已 PASS）

## 1. 用途

NIC Bonding 功能验证：bond 创建、配置、连通性（ping）、带宽（iperf3）、解绑，覆盖 6 种绑定模式 + 同卡/跨卡两种拓扑：

- **Same-NIC**：bond6 = ens6f0 + ens6f1（10.99.1.71 <-> 10.99.1.169）
- **Cross-NIC**：bond56 = ens5f0 + ens6f0（10.99.2.71 <-> 10.99.2.169）
- 验证测试：bond56 = ens5f0 + ens5f1（10.99.3.x，可靠链路）

## 2. 脚本清单

| 脚本 | 运行位置 | 作用 |
|---|---|---|
| `bond_test.py` | WSL（本地） | 双端编排版：Same-NIC mode 0/1/2/4/5/6 + Cross-NIC mode 0/1/4，自动出报告 |
| `bond_test_71.sh` | 71（客户端） | 服务器端版：同卡 6 模式 + 跨卡 3 模式全流程 |
| `bond_test_169.sh` | 169（服务端） | 与 71 版配套（提供 iperf3 server 与 bond 配置） |
| `run_on_71.sh` | 71（客户端） | 71 主控 + SSH 协调 169：Same-NIC 0/1/2/4/5/6 + Cross-NIC 0/1/4 |
| `sync_bond_test.sh` | WSL（本地） | 双端同步编排版（含 cleanup_all 深度清理） |
| `collect_evidence.py` | WSL（本地） | 证据采集 v1：单模式运行，保存全部原始输出 |
| `collect_evidence_v2.py` | WSL（本地） | 证据采集 v2：修复"旧 slave 未解除就建新 bond"问题，deep_clean 更彻底 |

## 3. 使用方法

### 3.1 前置条件

- 双机 71 / 169（root / <SSH_PASS>，`WSL = ["wsl", "-d", "Debian", "--"]`——Python 脚本通过 WSL Debian 的 sshpass 执行）
- 双端工具：nmcli、iproute2（ip）、iperf3、ping
- 脚本内写死输出路径 `D:\working2\7月\天翼云网卡\测试\绑定功能测试\`（Windows 侧）

### 3.2 执行

```bash
# 方式 1：71 上直接跑（自动 SSH 协调 169）
bash run_on_71.sh

# 方式 2：双端分别部署执行（71/169 同步）
#   bond_test_71.sh  -> 71
#   bond_test_169.sh -> 169
#   两端同一时刻各自 bash bond_test_xxx.sh

# 方式 3：WSL 本地编排（Python）
python3 bond_test.py           # 双端全模式
python3 collect_evidence.py    # 证据采集（单模式，存 evidence/）
python3 collect_evidence_v2.py # 证据采集 v2（深度清理后测）
bash sync_bond_test.sh         # WSL 内同步编排
```

### 3.3 输出

- 服务器端：`/root/bond_test_results/summary_<时间戳>.txt`（bond_test_71/169.sh）、`/root/bond_test_final.log`（run_on_71.sh）
- 本地：`test_report_<时间戳>.txt`（bond_test.py / sync_bond_test.sh）、`evidence/`（collect_evidence 系列）

## 4. 判据

- bond 创建成功（`/proc/net/bonding/bondX` 模式/MII 状态正确）
- ping 丢包率 0%（100 包）
- iperf3 带宽（balance-rr 双 10G 口叠加实测 ~17.2 Gbps）
- 解绑成功（`ip link del` + `nmcli con delete` 后接口恢复正常）

## 5. 剩余问题点

1. **ens6f0 物理链路不稳定**（首要排查项）：多次测试中 link down / flapping（MII down、ping 丢包 40~100%、不同轮次 up/down 波动），导致依赖 ens6f0 的测试结果不可靠。建议：检查 SFP+ 光模块/光纤连接、更换模块、BMC 层面查端口状态
2. **mode 4 (802.3ad/LACP) 直连场景不工作**：BOND_UP_FAIL，LACP 需交换机配置 LAG——属协议特性，非软件缺陷；直连测试场景预期不适用
3. **mode 6 (balance-alb) 首次测试未完成**：脚本超时 PENDING，需在可靠链路上重测
4. **物理插拔 failover 测试（PENDING）**：mode 1 拔线验证 failover 行为，用户要求最后执行（未做）
5. **跨卡绑定完整测试待补**：首次用 ens5f0+ens6f0 因 ens6f0 链路问题未完成，报告建议改用 ens5 可靠链路（10_Validation_ens5_mode0 已验证通过，为终极证据）
6. **早期证据不完整**：03-07 号测试因 bond slave 残留问题证据缺失，v2 脚本已修复该问题（先 deep_clean 再测）
7. **后续 48h 压测进度**：绑定网口压力测试 mode1/2/4 已 PASS（summary_report.txt，mode2 达 18.8G、mode4 18.8/18.7G）；mode6 压测收尾进行中

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [bond_test.py](bond_test.py) | Runs the controller-side bonding workflow through WSL. | Prepare both test hosts and review the case-specific interface assignments in the original README. |
| [bond_test_169.sh](bond_test_169.sh) | Supplies the peer side, including the test traffic service. | Execute on the assigned peer after adjusting the case variables and coordinating with the client. |
| [bond_test_71.sh](bond_test_71.sh) | Runs client-side bonding tests against the peer. | Match interfaces, addressing and bond case to the peer before use. |
| [run_on_71.sh](run_on_71.sh) | Performs the recorded client-side coordinated setup and cleanup. | Run only when reproducing the matching test pair layout. |
| [sync_bond_test.sh](sync_bond_test.sh) | Coordinates bond mode operations across both hosts. | Use the case-specific configuration from the original guide. The workflow changes or removes bond interfaces. |
