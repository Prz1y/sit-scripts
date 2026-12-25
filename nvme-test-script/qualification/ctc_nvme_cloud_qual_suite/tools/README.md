## SSD&HDD测试工具
#### 运行依赖：python3
#### 运行方式：python3 run.py
#### 配置文件说明:
1. config.ini为配置文件，[TestList]下为测试项，置1为运行，置0为不运行。请在各测试项下设置对应的配置。
#### 结果文件及文件夹说明:
1.结果存放在TestLog文件夹下，Execute_Test.txt为执行日志
2.各测试项日志存放在以测试项命名的文件夹下
###### 各测试项日志说明：

```
[Nvme_Log_Query_and_Collect]
1.error.log为错误日志，若不存在则说明不存在错误
2.disk_log/文件夹存放每个NVME盘的详细信息
3.system_log/文件夹存放系统日志，BMC SEL日志

[Nvme_Open_Source_Tool_Test]
1.error.log为错误日志，若不存在则说明不存在错误
2.disk_log/文件夹存放每个NVME盘的详细信息
3.system_log/文件夹存放系统日志，BMC SEL日志
注：#nvme format，nvme reset测试会自动跳过nvme类系统盘

[Nvme_Power_on_off_Stress]
1.error.log为错误日志，若不存在则说明不存在错误
2.info_log/文件夹存放每一圈测试前后的信息，包括NVMe盘速率、NVME盘数量、BMC SEL， NVME盘Smart信息
3.iostat_log/文件夹存放每一圈的iostat信息
4.system_log/文件夹存放系统日志，BMC SEL日志
5.fio_log/文件夹存放每圈的fio运行结果，命名格式为圈数_硬盘盘符

[Nvme_Problem_Location_Log]
1.error.log为错误日志，若不存在则说明不存在错误
2.disk_error_location_log/文件夹存放不同厂商工具收集到的硬盘日志
3.run_collect_tool_log/文件夹存放每一圈的不同厂商工具命令的运行结果
4.system_log/文件夹存放系统日志，BMC SEL日志
5.fio_log/文件夹存放每圈的fio运行结果，命名格式为圈数_硬盘盘符,若选择不带IO测试，则该文件夹为空
注：
####带IO测试多圈循环的是FIO，硬盘日志只收集一次；不带IO的多圈测试循环的是硬盘日志收集，因此disk_error_location_log下会按照圈数存放日志，若在该文件下没找到相关硬盘日志，请查看error.log
####FIO测试参数rate需要区别不同厂商硬盘，若rate需要调整，可自行在Nvme_Problem_Location_Log.py中的get_different_manufacturer_disk_rate函数进行调整

[Nvme_FW_Update_Down_Stress]
1.black_log/文件夹存放黑盒日志
2.fio_log/文件夹存放FIO日志
3.fw_log/文件夹存放FW升降级日志
4.init_log/文件夹存放稳态日志
5.iostat_log/文件夹存放iostat日志
6.smart_log/文件夹存放smart信息
7.system_log/文件夹存放系统日志，BMC SEL日志
8.write_read_log/文件夹存放dd日志
9.error.log为错误日志，若不存在则说明不存在错误
注：
####fio_log/只有当选择带IO时才有日志，write_read_log/只有选择不带IO时才有日志
####带IO测试需要配置NVMNE_Config.csv，且需要将FW放置fw/文件夹中

```

## Repository usage

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run.py](run.py) | Dispatches the functional test modules configured in config.ini. | From this directory configure the assigned devices, case flags and external dependencies, then `python3 run.py`. See the original README for case logs and destructive operations. |

### Subdirectories

- [CTC functional runner library](SITLib/README.md)
- [CTC functional modules](TestList/README.md)
- [Vendor firmware helper subsets](TestTool/README.md)
