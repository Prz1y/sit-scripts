# 海光Stream测试工具

### 1.工具简介及适用范围：
使用 stream 测试内存性能，支持海光三号、四号。

|信息|适用范围|
| ------------ | ------------ |
|OS|CentOS RHEL FangDe|
|平台| Hygon / AMD |
|BIOS| A/S|
|依赖环境|`python3`、`numactl`、`dmidecode`、`lscpu`（以及外部准备的 `SITLib/open64.tar.gz` 与预编译 `SITLib/stream.{80M,8,2G}`）|

### 2.工具版本：
目录与 [ReleaseNote.txt](ReleaseNote.txt) 为 **V1.10**（2025/8/7 新增 40GB 内存阈值：`Hygon 4/74/54/34` 小于 40GB 用 `stream.8`，否则用 `stream.2G`）；注意 `run.py` 内 `__version__` 仍写为 `"1.6"`。

|工具|说明|
|---|---|
| [run.py](run.py) | 主入口（Python 3.12+ 下 banner 非 raw 字符串会产生无害 `SyntaxWarning`） |
| [SITLib/stream.c](SITLib/stream.c) | STREAM 源码（`prepare_stream()` 已注释，默认直接使用预编译二进制） |
| `open64.tar.gz` | 需另行放入 `SITLib/`，`run()` 启动时会解压到 `/usr/local/` |

### 3.运行方式：

#### 参数说明
```bash
-h, --help
    显示帮助信息
--version, -v
    显示版本信息并退出
--single, -si
    整机单核模式
--multi, -mu
    整机全核模式
--loop LOOP, -l LOOP
    只对 single 和 multi 模式有效，运行圈数，默认 3 圈
--core_membind, -cm
    设置单 core 测试
--node_membind, -nm
    设置单 node 测试
--socket_membind, -sm
    设置单 socket 测试
--bind_mode, -bm
    设置绑定模式：1、当内存数量小于 1DPC 时，运行线程数指定为当前内存数量，对指定线程进行绑核测试，将线程绑定到内存所在 Die 的第一个 core；2、当内存数量大于 1DPC 时，运行线程数指定为 1DPC 的数量，将线程绑定到 1DPC 内存所在 Die 的第一个 core
```

未传任何模式参数时，默认依次执行 `single`、`multi`、`core_membind`、`node_membind`、`socket_membind`（不包含 `bind_mode`）。

#### 运行示例
- 运行整机全核心模式，并指定 5 圈
```bash
python3 run.py -mu -l 5
```
- 运行单 node 模式
```bash
python3 run.py -nm
```

### 4.注意事项
- 对于 PC 机型，需要将系统默认语言设置为英文（脚本内部也会设置 `LANG=en_US.UTF-8`），然后以 root 权限执行（需要 `dmidecode` 与写入 `/usr/local/`）。
- 仓库不包含 `SITLib/open64.tar.gz` 与预编译 `SITLib/stream.{80M,8,2G}`，运行前须补齐对应产物。

### 5.结果查看：
#### 日志存放位置：`log/<YYYY-MM-DD-HH-MM-SS>/<mode>/`
