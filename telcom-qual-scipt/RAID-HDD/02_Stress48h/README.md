# RAID 48 小时压力测试脚本

原测试使用的 HDD 主脚本位于 [`../01_Performance/HDD/hdd_fio_test.sh`](../01_Performance/HDD/hdd_fio_test.sh)。部署时将其与所选压力配置及执行脚本放在同一工作目录。

| 文件 | 用途 |
|---|---|
| [hdd_stress_48h_4raid.conf](hdd_stress_48h_4raid.conf) | 已记录的 RAID0/1/5/10 并发压力配置 |
| [hdd_stress_48h_12raid0.conf](hdd_stress_48h_12raid0.conf) | 准备阶段保留的 12 个独立 RAID0 备选配置 |
| [smoke_stress.conf](smoke_stress.conf) | 短测流程检查 |
| [prep_stress_20261022.sh](prep_stress_20261022.sh) | 历史布局准备脚本，会改变目标配置 |
| [launch_stress.sh](launch_stress.sh) | 身份、占用和配置检查，以及 tmux 启动 |
| [worker_stress.sh](worker_stress.sh) | 短测验证、正式负载及结束快照 |
| [watch_stress.sh](watch_stress.sh) | 原测试期间的只读监控 |
| [final_check_stress.sh](final_check_stress.sh) | 最终采集和检查 |
| [analyze_stress.py](analyze_stress.py), [check_stress_evidence.py](check_stress_evidence.py) | 结果分析及证据检查 |

包装脚本使用 `/root/hdd_stress_20261022`、历史机器/VD 身份及原准备流程生成的 `baseline/` 文件。复用前检查这些依赖。保留 12RAID0 备选配置不表示该布局的 48 小时测试已经通过。

核对目标环境并准备匹配基线后执行：

```bash
bash /root/hdd_stress_20261022/launch_stress.sh
```

检查执行脚本的 `state.txt`、正式结果文件及完成证据。启动成功或短测完成不能替代 48 小时测试完成结果。`history/` 保留准备、诊断及早期工作版本，来源对应关系见 `../SOURCE_INDEX.csv`。
