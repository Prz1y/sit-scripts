# 性能测试脚本

HDD 与 SSD 的 `hdd_fio_test.sh` 分别保留，使用时选择与配置配套的主脚本。

| 入口 | 用途 |
|---|---|
| [HDD/hdd_fio_test.sh](HDD/hdd_fio_test.sh) | 原 HDD 性能矩阵主脚本及报告生成 |
| [HDD/hdd_jbod_12.conf](HDD/hdd_jbod_12.conf) | 已记录的 12 盘 JBOD 性能矩阵 |
| [HDD/hdd_raid0_12.conf](HDD/hdd_raid0_12.conf) | 已记录的 12 个独立单盘 RAID0 VD 性能矩阵 |
| [HDD/hdd_fio_vd_176_multi.conf](HDD/hdd_fio_vd_176_multi.conf) | 已记录的 RAID0/1/5/10 VD 并发矩阵 |
| [HDD/launch_jbod.sh](HDD/launch_jbod.sh), [HDD/worker_jbod.sh](HDD/worker_jbod.sh) | JBOD 启动、短测检查、正式负载及快照采集 |
| [HDD/launch_raid0.sh](HDD/launch_raid0.sh), [HDD/worker_raid0.sh](HDD/worker_raid0.sh) | 独立 RAID0 启动及执行脚本 |
| [SSD/hdd_fio_test.sh](SSD/hdd_fio_test.sh) | 基于原脚本最小扩展的 SSD 版本，增加预处理和阶段调度 |
| [SSD/ssd_fio_test.template.conf](SSD/ssd_fio_test.template.conf) | 尚未指定设备的 SSD 模板，`ACK_DESTRUCTIVE=0` |
| [SSD/JBOD](SSD/JBOD/) | 已记录的 12 块 SSD 配置、目标清单、校验及运行脚本 |
| [SSD/4VD](SSD/4VD/) | 已记录的 RAID1/5/10/0 并发配置、目标清单、校验及运行脚本 |
| [SSD/12RAID0](SSD/12RAID0/) | 已记录的 12 个独立 RAID0 配置、目标清单、校验及运行脚本 |

## 直接执行性能矩阵

参照相应示例，为已授权目标准备配置。主脚本接收配置路径；续跑时指定原结果目录：

```bash
bash hdd_fio_test.sh /path/to/verified.conf
bash hdd_fio_test.sh /path/to/verified.conf --resume /path/to/original_result
```

已记录的 HDD 矩阵使用 `libaio`、`direct=1`，每点预热 30 秒、正式运行 300 秒。HDD 多 job 顺序测试按配置设置 80G 偏移增量。HDD 配置控制写缓存处理；SSD 配置保留原写缓存状态，偏移增量为零。

SSD 矩阵每设备包含 58 个组合。JBOD 和 12RAID0 正式配置启用 128K 顺序满盘写两遍，再按各测试块大小进行随机写预处理。4VD 配置对应用户指定关闭预处理的轮次。各预处理策略与其原测试轮次配套，不直接套用到其他布局。

输出包括 fio JSON/job 文件、逐点日志、CSV 汇总及 `HDD_test_report.xlsx`；SSD 扩展版还输出预处理结果。SSD 测试的报告文件名仍为 `HDD_test_report.xlsx`。

## 已记录的持久运行脚本

SSD 包装脚本使用 `/root/raidprof`。将 SSD 主脚本和所选布局的配置、校验脚本、运行脚本、目标清单部署到该目录，保留原文件名。一次运行一种布局。清单包含历史机器及硬盘身份，必须与本轮实机核对结果一致。

JBOD 校验脚本读取 `/root/raidprof/active_mapping.path`，该文件应保存映射 JSON 的绝对路径。确认映射正确并按原文件名部署后，指针内容如下：

```bash
printf '%s\n' /root/raidprof/ssd12_targets_20261103.json > /root/raidprof/active_mapping.path
```

目标及配置核对完成后的运行接口：

```bash
bash /root/raidprof/run_ssd12.sh /root/raidprof/hdd_fio_<unique_run>
bash /root/raidprof/run_ssd4vd.sh /root/raidprof/hdd_fio_4vd_<unique_run>
bash /root/raidprof/run_ssd12raid0.sh /root/raidprof/hdd_fio_12raid0_<unique_run>
```

通过 tmux 启动所选命令，保持长测持续运行。各包装脚本为对应布局加锁，执行身份及配置校验，采集前后快照和 iostat，记录主脚本退出码并检查结果完整性。预期计数固定为原矩阵：12 设备为 696 个性能点，4 VD 为 232 个性能点；启用预处理的 12 设备轮次为 84 个预处理点。更换矩阵时需同步检查这些断言。

HDD 启动脚本保留 `/root/hdd_jbod_20261022` 和 `/root/hdd_raid0_20261022` 固定路径，并依赖源码中引用的准备文件及基线。历史准备脚本可通过 `SOURCE_INDEX.csv` 定位；直接执行性能矩阵主脚本不依赖这些包装脚本。
