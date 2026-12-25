# FW 升降级测试脚本说明

> 对应测试目录：`D:\working2\7月\天翼云网卡\测试\FW升降级测试\`
> 测试结果：**PASS**（2026-07-22，详见该目录下 `测试报告.txt`）

## 1. 用途

RP1000 万兆网卡（北京网迅，txgbe 驱动）FW 升降级 + 驱动安装/卸载的自动化验证：

- 3 轮 FW 升降级（0x50520011 <-> 0x00020011），每轮 3 卡 6 口全量验证（用例 3~9 项）
- flash 后 6 口 FW 识别正确性
- 重启 / DC 断电 / AC 下电各 3 次稳定性验证
- txgbe 驱动安装/卸载（make/install/rmmod/modprobe）

## 2. 脚本清单

| 脚本 | 运行位置 | 作用 |
|---|---|---|
| `fw_test_control.sh` | WSL（本地控制端） | 主控：通过 SSH+ipmitool 编排整个测试流程，含 `--dry-run` 预检 |
| `fw_test_helper.sh` | 服务器 <SERVER_HOST> `/root/` | 服务器端执行单元：verify / flash-upgrade / flash-direct / driver-install / driver-uninstall / baseline |

## 3. 使用方法

### 3.1 前置条件

- 测试服务器：**<SERVER_HOST>**（root / <SSH_PASS>），BMC：**<BMC_IP>**
- 服务器上需就绪（脚本内路径 `/root/C022014-C02202Q_FW_0x00020011/`）：
  - `wxtool-3.7.4.zip`（网迅刷 FW 工具，首次运行自动解压到 /root/wxtool）
  - `txgbe-1.3.5.1.zip`（目标驱动源码）
- 本地 WSL 需有 `sshpass`（**必须用 WSL 内的 sshpass 1.10**，Windows 版会误判密码）
- 凭据已内嵌在脚本顶部变量（SERVER_IP/SERVER_PASS/BMC_IP/BMC_USER/BMC_PASS），脚本内含真实密码，注意保管

### 3.2 执行

```bash
# 在 WSL 中，进入脚本所在目录：
bash fw_test_control.sh --dry-run   # 先做预检（不实际执行）
bash fw_test_control.sh              # 正式执行 3 轮升降级 + 全量验证
```

### 3.3 helper 子命令（一般由 control 自动调用，也可手动执行）

```bash
# 在 169 上：
bash fw_test_helper.sh baseline <输出目录>
bash fw_test_helper.sh flash-upgrade <镜像目录> <输出目录>
bash fw_test_helper.sh flash-direct <镜像路径> <槽位> <输出目录>
bash fw_test_helper.sh driver-install <输出目录>
bash fw_test_helper.sh driver-uninstall <输出目录>
bash fw_test_helper.sh verify <输出目录>
```

### 3.4 输出

- 结果目录：服务器 `/root/fw_test_results_<时间戳>/`（每步原始输出已存档）
- 控制端日志：`fw_test_run*.log`（见测试目录）

## 4. 判据（PASS 标准）

1. 3 轮 9/9 次 flash 全部成功，flash 后 6 口 FW 识别正确
2. reboot x3 / DC 断电 x3 / AC 下电 x3 后 lspci/ethtool/ifconfig 均正常
3. 驱动安装/卸载 EXIT_CODE=0
4. dmesg/journalctl/BMC SEL 无新增异常（排除系统既有 SELinux/IMA/PCP 报错）

## 5. 剩余问题点

- **无已知剩余问题**：2026-07-22 测试报告判定 PASS，3 轮升降级 9/9 成功，重启/断电全过，日志无新增异常。
- 注意事项（非缺陷）：
  - 脚本内嵌服务器 root 与 BMC 凭据，若密码轮换需同步更新脚本顶部变量
  - helper 依赖 `unzip`，服务器若缺包需先 `yum install unzip`
  - 本目录脚本与 `OS安装与网卡识别测试/` 下两脚本**内容完全相同**（同一套 FW 测试脚本的副本），改动时注意同步

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [fw_test_control.sh](fw_test_control.sh) | Runs the upgrade/downgrade workflow from a WSL controller using SSH and IPMI. | Follow the original guide for expected firmware, paths, execution role and the required restart transitions. |
| [fw_test_helper.sh](fw_test_helper.sh) | Captures baselines, changes the driver or flashes firmware on the SUT. | Use `bash fw_test_helper.sh verify <output-dir>` for the verify action. Use the documented flash/install modes only for the selected qualification case. |
