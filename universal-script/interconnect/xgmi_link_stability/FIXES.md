# XGMI Stress 工具 V2.2 修复版 — 修复说明

> 基于对 V2.1 交付包的独立复核（双 agent 验证 + 源码逐行核对），本修复版仅做"一致性修复"：
> 修复确定的代码 bug、使文档与 V2.x 实际行为对齐、标注预留接口。
> **未改变实际测试行为**，未启用/禁用任何业务判定逻辑。

## 一、已修复（代码 bug + 文档对齐）

| # | 文件 | 原行号 | 问题 | 修复方式 |
|---|---|---|---|---|
| 1 | SITLib/utils.py | 405-406 | `get_config` bare `except` 吞异常后**隐式 return None**；调用方 `re.search("yes", None)` 抛 `TypeError`（潜伏崩溃，启用 get_combinations 即触发） | 改为 `except Exception as e` 并显式 `return None`；调用方判空 |
| 2 | run.py | 214 | `re.search("yes", get_config("ENV","SpecifyTestNode"), ...)` 直接传入可能为 None 的返回值 | 先取 `specify_node_cfg = get_config(...)`，`if specify_node_cfg and re.search(...)` 判空 |
| 3 | SITLib/black_white.py | 195 | 末尾 `check_messages()` 裸调用，无 `__main__` 守卫；被 import 即触发副作用（写文件/执行命令） | 加 `if __name__ == '__main__':` 守卫 |
| 4 | README.md | 37-38, 47-50 | 文档化 `-nm/--non_machinecheck` 参数，但 argparse 未注册；照抄 `./run.py -t 43200 -nm` 报 `unrecognized arguments` | 移除 `-nm` 参数说明及示例；运行示例对齐真实入口 |
| 5 | README.md | 53-68 | "结果查看"描述 MachineCheck/HwMonitor/MessagesRecord/SmartError/BMC黑盒 等产出，V2.x 代码均不产出 | 重写为 V2.x 实际产出：SystemLog(messages/dmesg/sel)、TestErrorLog 黑白名单、ResultLog/StressAppTest.log |
| 6 | README.md | 13-20 | 版本表称 machinecheck/HW Monitor 为当前组件，实际 run() 不调用 | 标注为"V1 预留接口，V2.x 不调用" |
| 7 | run.py | 146, 200 | `hardware_monitor`/`get_combinations` 无预留标注，易被误认为运行链一部分 | 补 docstring 标注 "[V2.x reserved] run() 不调用" |
| 8 | ReleaseNote.txt | 顶部 | 无 V2.2 记录 | 追加 V2.2 修复条目 |

## 二、已标注但未改业务语义（预留，保留原状）

| 项 | 位置 | 说明 |
|---|---|---|
| MachineCheck 系列 | utils.py:111/163/183, run.py:12-13 import | V1 预留接口，ReleaseNote 自述"预留"。保留代码与 import，仅 docstring/README 标注不调用 |
| HwMonitor 系列 | utils.py:339, run.py:146/151 | 同上 |
| get_combinations / SpecifyTestNode | run.py:200, run.py:68 注释禁用 | 预留接口，run.py:68 注释 `#self.combination_list = self.get_combinations()` 保留 |
| keys.json SEL/SDR/storcli/SMART 段 | keys.json black_list[1/2/3], smart_* | black_white.py 仅读 black_list[0]；其余段为预留配置，README 已标注"暂不生效" |

## 三、未修复（需业务/用例维护方确认，不在本工具可修范围）

| 项 | 出处 | 说明 | 建议 |
|---|---|---|---|
| 用例文档引用 `sh XGMI_Stress.sh` | 用例.md 步骤2 / 步骤1预期 | 工具包内无此脚本，真实入口 `./run.py -t 43200` | 用例维护方更新为 `./run.py -t 43200` |
| 用例"Systemlog" vs 代码"SystemLog" | 用例.md 步骤3 vs run.py:39 | 大小写不一致 | 用例维护方统一为 SystemLog |
| 用例统计百分比不闭合 | 用例.md 头部 | 通过率69.23%+失败率15.38%+锁定率3.85%=88.46%，3次/26无类别；Bug数5≠失败率对应4次 | 用例维护方核对 |
| 用例期望 HwMonitor/BMC黑盒/MachineCheck 产出 | 用例.md 步骤3预期 | V2.x 代码不产出这些 | 需确认：是用例要求工具补回这些能力，还是用例应随 V2.x 精简 |
| SEL/SDR/storcli 黑白名单是否启用 | keys.json + black_white.py | collect_log 收了 sel.log 但不判 SEL 黑白名单 | 需业务确认是否启用 black_list[1] 判定 |
| .idea/ 随原包冗余 | 原包 .idea/ | JetBrains 工程文件 | 本修复版已排除；原包未动 |

## 四、验证

- 语法：`python -m py_compile run.py SITLib/utils.py SITLib/black_white.py` 通过
- 行为：run() 链未变 = clear_log → prepare_directory → run_xgmi → collect_log
- 文档：README 参数/示例/结果查看与代码实际产出一致

## 五、文件清单（修复版 common-all-all-server-hw-xgmistress_fixed_v2.2/）

```
README.md                       重写
ReleaseNote.txt                 追加 V2.2
FIXES.md                        新增（本文件）
run.py                          3 处编辑
SITLib/utils.py                 1 处编辑（get_config）
SITLib/black_white.py           1 处编辑（__main__ 守卫）
SITLib/keys.json                未改（预留配置，README 标注）
SITLib/White-Black_List.csv     未改
SITLib/stressapptest-1.0.9.tar  未改
SITLib/__init__.py              未改
```

原交付包 `extracted_xgmistress/common-all-all-server-hw-xgmistress/` 保持原状，未做任何改动。
