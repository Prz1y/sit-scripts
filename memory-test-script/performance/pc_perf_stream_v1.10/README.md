# 海光Stream测试工具

### 1.工具简介及适用范围：
使用stream测试内存性能，支持海光三号、四号    

|信息|适用范围|
| ------------ | ------------ |
|OS|CentOS RHEL FangDe|
|平台| Hygon / AMD |
|BIOS| A/S|
|依赖环境|python3|

### 2.工具版本：工具版本V1.6，包含软件工具版本如下表：
|工具|版本|  
|---|---|  
| stream.c |  |
| open64.tar.gz |  |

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
    只对single和multi模式有效, 运行圈数, 默认3圈
--core_membind, -cm 
    设置单core测试
--node_membind, -nm 
    设置单node测试
--socket_membind, -sm 
    设置单socket测试
--bind_mode, -bm
    设置绑定模式，1、当内存数量小于1DPC时，运行线程数指定为当前内存数量，对指定线程进行绑核测试，将线程绑定到内存所在Die的第一个core，2、当内存数量大于1DPC时，运行线程数指定为1DPC的数量，将线程绑定到1DPC内存所在Die的第一个core

```

#### 运行示例
- 运行整机全核心模式，并指定5圈
```bash
./run.py -mu -l 5
```
- 运行单node模式
```bash
./run.py -nm
```


### 4.注意事项
    对于PC机型，需要将系统默认语言设置为英文，然后以root权限执行，最好sudo -i 切换到root账户下

### 5.结果查看：
#### 日志存放位置： log/
