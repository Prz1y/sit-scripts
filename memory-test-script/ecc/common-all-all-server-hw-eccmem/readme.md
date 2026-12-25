# eccmem 工具说明文档

- Author: liyl11 (liyl11@cancon.com.cn)

本工具依赖 kkmmap 驱动， 因此需要先安装 kkmmap 内核模块。

可以直接运行 `make install` 进行安装依赖。

```shell
make install
```

## 1. 安装 kkmmap

kkmmap 依赖于系统内核版本， 需要即时编译安装， 因此需要系统安装与内核版本一致的 kernel-devel 包。

### 1.1 安装 kernel-devel

安装的 kernel-devel 需要符合当前的内核版本， 可用 `uname -a` 查看， 例如： 

```shell
[root@localhost liyl11]# uname -a
Linux localhost.localdomain 4.19.113-55.nfs4.x86_64 #1 SMP Fri Mar 29 13:07:01 CST 2024 x86_64 x86_64 x86_64 GNU/Linux
[root@localhost liyl11]#
```

因此需要安装 4.19.113-55 版本的 kernel-devel 包。

```shell
[root@localhost kkmmap-master]# yum list | grep kernel-devel
kernel-devel.x86_64                  4.19.113-55.nfs4                                  @System
mlnx-ofa_kernel-devel.x86_64         23.07-OFED.23.07.0.5.0.1.nfs4.4.19.113_55         @anaconda
kernel-devel.x86_64                  4.19.113-59.nfs4                                  updates
[root@localhost kkmmap-master]
```

然后使用 yum install

```shell
yum install kernel-devel-4.19.113-55.nfs4.x86_64
```

注意， 安装的时候按照这个次序， 否则可能无法正常安装软件包： 

```shell
包名-版本号-发布次数-发行商-平台
```

### 1.2 编译安装 kkmmap

内核源码包安装完成后， 可在 eccmem 目录下执行 `make` 命令进行编译， 编译得到 kkmmap.ko 文件在 kkmmap 和 modules 目录下。 执行如下命令进行安装内核模块。

```shell
# 编译
make
# 安装
insmod modules/kkmmap.ko
```

## 2. 安装依赖

可执行如下命令进行 pip 依赖包安装：

```bash
pip3 install -r requirements.txt
```



如果存在网络问题， 可使用如下命令代替:

```bash
pip3 install --upgrade pip -i https://pypi.org/simple
pip3 install -r requirements.txt -i https://pypi.org/simple
```

如有安装问题， 可参考下方的常见问题， 或直接联系 liyl11


## 3. 执行

本工具在 Python3 环境中执行， 可以直接使用命令执行 

```shell
python3 run.py
```

- `--p_num` 参数， 指定进程数， 进程数默认为 CPU 核数的两倍。
- `--always` 参数， 用于指定工具是否一直运行， 默认为 `False`
- `--runtime` 参数， 用于指定工具运行时间， 指定时间内一直运行， 默认 0 秒, 即默认扫描一遍就停止

```shell
# CPU 核数
grep -i ^processor /proc/cpuinfo | wc -l

python3 run.py --p_num=128

python3 run.py --always True
```

## 4. 配置文件

```conf
[mem_scan]
# 每个扫描区间的间隔大小
threshold = 2
# 扫描次数, 0 表示一直扫描
scan_time = 1
```

- `threshold` 正常不需要变动
- `scan_time` 设置扫描次数， 默认扫描一次， 即扫描一轮完整内存后， 自动停止。 设置为 0 表示一直扫描， 除非手动停止

注意: scan_time 控制的是 memtester 执行次数

## 5. 常见问题

1. 安装 pip 包时出现了如下错误：
    
    ```text
    ERROR: Cannot uninstall 'PyYAML'. It is a distutils installed project and thus we cannot accurately determine which files belong to it which would lead to only a partial uninstall.
    ```

    可使用如下命令修复
        
    ```shell
    pip3 install --ignore-installed PyYAML


    pip3 install --ignore-installed PyYAML -i https://pypi.org/simple
    ```

2. 如果pip3未安装，需要先安装pip3
   1) 检查pip3是否安装，若安装则命令返回版本号
      pip3 -V
   2) 安装pip3
      python3 -m ensurepip --default-pip
   3) 升级pip3版本
      python3 -m pip install --upgrade pip
   4) 检查pip3版本，若版本正常则返回安装依赖包 
      pip3 -V

## Repository usage

### How to use

The copy here includes sources and configuration. Build kkmmap against the active Linux kernel and provide the matching memtester executable before running the suite. Use the vendor README for exact setup and the parser's live options.

### Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run.py](run.py) | Sequences memory load and memscan. | Run from the suite directory with the prepared eccmem.conf and the options documented above. Use `python3 run.py --help` to confirm the current CLI. |

### Subdirectories

- [ECC kernel mapping sources](kkmmap/README.md)
- [ECC support library](libcommon/README.md)
- [ECC scanning modules](memscan/README.md)
