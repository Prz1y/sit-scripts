# HygonMemCert 驱动的 AVL 测试策略 v2（2026-11-25）

依据：610407 Rev 004（2026-11-12）、工作簿《7447N CXMR4E832R8AS-CB1C Memory AVL Test Plan.xlsx》、
`海光认证工具使用说明.pdf`、`验证说明20261125.txt`、工具 README。

## 1. 总体原则

海光 HygonMemCert V0.1.7 作为五项 AVL 测试的**主执行引擎**，三台并行、单次 `auto` 全自动完成；
610407 §4 点名而工具不含的工具（OpenCC STREAM 5.10）由本地 kit 补跑。所有原始证据按机器归档。

## 2. 覆盖映射与差异处理

| 610407 项 | 工具 suite | 处理 |
| --- | --- | --- |
| §7.1 记录 | 1-BasicInfo | 直接使用；另补 ABL 版本与 BIOS 截图 |
| §6.1 带宽（Stream 5.10） | 2-Perf-Bandwidth（hygon_mem_bw） | **标准点名 Stream 5.10**，正式证据用本地 kit `run-avl-stream`（OpenCC STREAM 5.10）跑 5 次取最佳 Copy；工具带宽值作交叉参考 |
| §6.2 延迟（lat_mem_rd，预取器关） | 3-Perf-Latency（lat_mem_rd-hygon） | 与 lat_mem_rd 同源，可作正式证据；**前提：BIOS 硬件预取器关闭**（见 §4） |
| §6.3 压力（Memtester+StressAppTest 各 48h） | 4/5-AVL-Stress-1/2（hygon_avl_stress_1/2，各 172800 s） | 以工具压测为主（验证说明即如此配置）；**已确认**（2026-11-25 操作员确认压测工具更换无问题）；本地 kit 保留为补跑路径 |
| §6.4 Margin（fastboot 关，2 轮） | 10-MemMargin（HygonMargin） | 匹配（3 台×2 轮=6 轮） |
| §6.5 PowerCycle（Warm 200 + DC 50） | 7-PowerCycle-Reboot / 8-PowerCycle-DC | Reboot 200 ✓；**DC 由 20 改为 50**（标准 §6.5 为 50，验证说明写 20，取标准并请海光确认）；AC=0 |

## 3. 生效配置（hconfig.ini，三台一致）

```ini
[Runtime]
stress-1 = 172800      # 48 h
stress-2 = 172800      # 48 h
linpack  = 86400       # H 系列专项；610407 无此项——保留/置 0 待定

[AC_BlackBox]
IP     = <ac-blackbox-ip>
Socket = 11
Delay  = 30,30

[TestSuites]
1-BasicInfo         = 1
2-Perf-Bandwidth    = 1
3-Perf-Latency      = 1
4-AVL-Stress-1      = 1
5-AVL-Stress-2      = 1
6-AVL-Linpack       = 1
7-PowerCycle-Reboot = 200
8-PowerCycle-DC     = 50
9-PowerCycle-AC     = 0
10-MemMargin        = 2
```

## 4. BIOS 档位（工具无法中途改 BIOS，故先设定、跑完恢复）

**认证窗口统一档（auto 全程）**：

| 项 | 值 | 依据 |
| --- | --- | --- |
| MemoryECCErrorThresholdCountType | MCA Type | 610407 §6.3 / PDF §四.1 |
| MCAMemoryERRORThresholdCount | 1 | 同上 |
| MemoryLeakyBucketInterval | 0 | 同上 |
| SeparateMemoryErrorLog | Disable | PDF §四.1（11-24 截图未覆盖，需确认） |
| MemoryFastboot | Disable | 610407 §6.4 注（Margin 必需） |
| MemoryMBIST→MarginToolTestEnable | Enable | PDF §四.2 |
| 硬件预取器 | Disable | 610407 §6.2（延迟项前提） |

说明：fastboot 关闭后每次冷/热启动为全量内存训练，250 轮 PowerCycle 会显著变慢（估 8–20 h 额外耗时），
这是"单次 auto 零人工干预"的代价。备选：分两段跑（1–9 用 fastboot 开 + 预取器关；10 Margin 单独
一轮用 fastboot 关），可省时间但需两次 BIOS 操作。**默认推荐单档全程**，跑完恢复压力档。

**恢复**：auto 结束（Margin 完成）后恢复原压力档（fastboot 打开等），并截图留证。

## 5. 执行顺序与时间线（每台并行）

1. T0 预检：license save、BIOS 档位确认（截图）、主机空闲、时区/NTP。
2. T0：**STREAM 5.10 补跑**（本地 kit，空闲时，压力档下，5 次取最佳 Copy）+ 可选 lat_mem_rd 交叉。
3. T0+~1 h：切认证档 BIOS → tmux 内 `./HygonMemCert auto`。
4. +1–3 h：BasicInfo / Bandwidth / Latency 完成。
5. +120 h：Stress-1/2 各 48 h 完成（窗内 ECC 计数按 §6.3 判：≤5 条、≤1 台、≤1 通道、无 UE）。
6. +120–140 h：PowerCycle 200 + 50（逐圈 dmesg/DIMM 核对）。
7. +140–150 h：Margin ×2 轮。
8. 收尾：`upload`（网络受限则人工打包）→ 拉取 `log/`、`result/`、`history/` → 归档 → 恢复 BIOS。

整体约 **6–7 天/台**（三台并行）。

## 6. 判定阈值（610407）

- STREAM Copy 效率（749X 表，2Rx8）：≥66%；本 DIMM Rank=2 → 2Rx8。**H 系列/5600 MT/s 阈值需海光确认**（标准表仅 4400/4800）。
- Lmbench 1DPC 本地延迟：749X 表 4400→105 ns、4800→100 ns；**5600 及 H 系列阈值待确认**。
- 压力：96 h/台、无 UE/宕机/异常重启；ECC 合计 ≤5 且仅 1 台 1 通道。
- DQ Margin：749X Rx Up/Down ≥34.375 mV、Tx Up/Down ≥33 mV、Rx 左右 ≥5、Tx 左右 ≥7（UI/64）；6 轮全过。
- PowerCycle：Warm 200 + DC 50，无宕机/DRAM CE/内存报错/掉条。

## 7. 待海光/你确认的清单

1. 7447N（C86-4G/H）@5600 MT/s 的 STREAM Copy、Lmbench、DQ Margin 阈值（标准表未覆盖）。
2. DC 圈数 50（标准）vs 20（验证说明）——按 50 执行，请确认。
3. ~~工具压测引擎（hygon_avl_stress_1/2）替代 Memtester/StressAppTest 是否被认可。~~ 已确认（2026-11-25）。
4. Linpack 是否保留（H 默认 24 h）。
5. BIOS `SeparateMemoryErrorLog=Disable` 需截图确认。
6. ABL 版本（§7.1 要求记录，目前未取得）。
