# XGMI Stress压力测试工具

> **V2.2 修复版说明**：本版本基于 V2.1 代码做一致性修复（代码 bug + 文档对齐），**未改变实际测试行为**。
> 实际运行路径 = `clear_log → prepare_directory → run_xgmi（单次 stressapptest --remote_numa）→ collect_log`。
> 详见 `FIXES.md`。

### 1.工具简介及适用范围：
cpu 多node之间内存带宽压力测试

 
|信息|适用范围|
| ------------ | ------------ |
|OS|CentOS / RHEL / FangDe / Debian / Ubuntu / Fedora（系统日志自动兼容）|
|平台| ALL  |
|BIOS| A/S|
|依赖环境|python3（`run.py` 需要 `SITLib/stressapptest-1.0.9.tar`，本仓库未随包附带，运行前需自行放置）|

### 2.工具版本：工具版本V2.2（修复版，基于 V2.1），包含软件工具版本如下表：
|工具|版本|V2.x 是否调用|
| ------------ | ------------ | ------------ |
|stressapptest|1.0.9|是（实际压力工具）|
|通用machinecheck|SVN上最新版本|否（V1 预留接口，run() 不调用）|
|通用HW Monitor|SVN上最新版本|否（V1 预留接口，run() 不调用）|

> V2.x 起 `run()` 不再执行 machinecheck / HwMonitor；相关函数（`get_machine_check`/`do_machine_check`/`diff_machine_check`/`hardware_monitor`/`get_hwmonitor`）作为预留接口保留在代码中，默认不启用。

### 3.运行方式：
#### 参数说明
```bash
-h, --help
        显示帮助信息并退出
--version, -v
        显示版本信息并退出
--runtime RUNTIME, -t RUNTIME
        设置运行时长(默认43200秒).
--percentage PERCENTAGE, -p PERCENTAGE
        percentage of memory used (default is 0.94).
```

> 说明：V2.x 不再支持 `-nm/--non_machinecheck` 参数（machinecheck 本就不在 `run()` 链中执行）。
> 历史文档中的 `-nm` 示例已移除，照抄会触发 `unrecognized arguments`。

#### 运行示例
- 执行43200秒（12小时）压力测试
```bash
./run.py -t 43200
```
- 自定义内存占用比例
```bash
./run.py -t 43200 -p 0.90
```

### 4.结果查看：
#### 日志存放位置：log/

    - ./log/RawLog/SystemLog/   messages.log / dmesg.log / sel.log（系统与 BMC SEL 原始日志）
    - ./log/TestErrorLog/SystemErrorLog/   black.log / white.log（messages 黑白名单判定结果）
    - ./log/ResultLog/StressAppTest.log   stressapptest 压测输出

#### 日志说明：

    - messages.log / dmesg.log：程序结束后收集的系统日志（`run.py` 与 `SITLib/black_white.py` 均按 `/var/log/messages` → `/var/log/syslog` → `journalctl --no-pager -o short-traditional` 顺序回退；`clear_log` 在 journald-only 系统上执行 `journalctl --rotate && journalctl --vacuum-time=1s`）
    - sel.log：ipmitool sel elist 输出
    - black.log：命中黑名单关键字的报错日志及解释（未命中白名单的剩余项）
    - white.log：命中白名单关键字、被豁免的报错日志
    - StressAppTest.log：stressapptest 运行输出（含通过/失败状态）

> 注：`black_white.py` 当前仅套用 `keys.json` 的 `black_list[0]`（dmesg/messages 段）；
> `black_list[1/2/3]`（SEL / SDR / storcli）与 `smart_ssd/smart_hdd/bps` 为预留配置，暂不生效。
> BMC 黑盒日志 / MachineCheckLog / MessagesRecord / SmartError 等目录在 V2.x 中不产出。

### 5.预留接口（默认不启用，需测试工程师按需开启）：

- `get_combinations()` / config.ini `[ENV] SpecifyTestNode`：按项目主板 CPU 互联拓扑指定测试 node 组合。
  启用前需在同级目录提供 `config.ini`（默认缺省即按双向跨 Socket 处理，不影响运行）。
- `hardware_monitor()` / `get_hwmonitor()`：拉起 HwMonitor 监控（需 SVN/本地工具包）。
- `get_machine_check()` / `do_machine_check()` / `diff_machine_check()`：测试前后 MachineCheck 对比（需 MachineCheck 工具包）。

启用预留接口需在 `run()` 中显式调用对应方法；当前 `run()` 不调用上述任何预留方法。
