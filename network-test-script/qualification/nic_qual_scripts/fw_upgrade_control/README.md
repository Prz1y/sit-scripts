# FW 升降级测试脚本说明

## 1. 用途

RP1000 万兆网卡（北京网迅，`txgbe` 驱动）固件升降级 + 驱动安装/卸载自动化验证：

- 3 轮 FW 升降级（`0x50520011` <-> `0x00020011`），每轮多口全量验证
- flash 后 FW 识别、reboot / DC / AC 循环后设备识别验证
- `txgbe` 驱动安装/卸载（`make`/`install`/`rmmod`/`modprobe`）

## 2. 脚本清单

| 脚本 | 运行位置 | 作用 |
| --- | --- | --- |
| [fw_test_control.sh](fw_test_control.sh) | WSL / 控制端 | 主控：通过 SSH + `ipmitool` 编排整个测试流程，支持 `--dry-run` 预检 |
| [fw_test_helper.sh](fw_test_helper.sh) | 目标服务器（上传至 `/root/fw_test_helper.sh`） | 服务器端执行单元：`verify` / `flash-upgrade` / `flash-direct` / `driver-install` / `driver-uninstall` / `baseline` |

## 3. 使用方法

### 3.1 前置条件与环境变量

- 两个脚本均**不再内嵌密码**，运行前必须通过环境变量提供：
  - `SERVER_PASS`：**必填**（`fw_test_control.sh`）
  - `BMC_PASS`：**必填**（`fw_test_control.sh` 与 `fw_test_helper.sh`）
  - `SERVER_IP` / `BMC_IP`：可选环境变量覆盖默认目标地址
- 目标服务器需预先就绪 `/root/C022014-C02202Q_FW_0x00020011/` 下的：
  - `wxtool-3.7.4.zip`（首次运行自动解压到 `/root/wxtool`）
  - `txgbe-1.3.5.1.zip`（目标驱动源码）
- 控制端需 `sshpass`、`ssh`、`scp`、`ipmitool`；目标端需 `unzip`、`lspci`、`ethtool`、`ip`、`dmidecode`、`ipmitool`。

### 3.2 执行

```bash
export SERVER_IP='<sut-ip>'
export SERVER_PASS='<sut-root-password>'
export BMC_IP='<bmc-ip>'
export BMC_PASS='<bmc-password>'

bash fw_test_control.sh --dry-run   # 预检（不实际刷写/卸载/重启）
bash fw_test_control.sh             # 正式执行 3 轮升降级 + 全量验证
unset SERVER_PASS BMC_PASS
```

`fw_test_control.sh` 会在重启后通过 `ensure_helper` 检查并自动重新上传 `fw_test_helper.sh` 到 `/root/fw_test_helper.sh`。

### 3.3 `fw_test_helper.sh` 子命令

```bash
# 在目标服务器上（需先设置 BMC_PASS，可选 BMC_IP）：
bash fw_test_helper.sh verify [输出目录]            # 默认 /tmp/fw_test_verify
bash fw_test_helper.sh baseline [输出目录]          # 默认 /tmp/fw_test_baseline
bash fw_test_helper.sh flash-upgrade [镜像目录] [输出目录]
bash fw_test_helper.sh flash-direct <镜像路径> [槽位] [输出目录]   # 默认槽位 81:00.0
bash fw_test_helper.sh driver-install [输出目录]    # 默认 /tmp/fw_test_driver
bash fw_test_helper.sh driver-uninstall [输出目录]  # 默认 /tmp/fw_test_driver
```

### 3.4 输出

- 目标服务器：`/root/fw_test_results_<时间戳>/`（每个命令的原始输出与 `EXIT_CODE` 均保存为 `<label>.log`）。
- 判据：3 轮 flash 全部成功、重启/断电后网卡识别正常、驱动安装/卸载退出码为 `0`、`dmesg`/`journalctl`/BMC SEL 无新增硬件异常。
