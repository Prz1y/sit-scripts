# -*- coding: utf-8 -*-
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-23 10:20
#
# Filename: config.py
#
# Description: 
#
# =============================================================================
"""
import configparser
import logging
import fcntl
import os
from multiprocessing import Queue
import datetime
import functools
import atexit



current_dir = os.path.dirname(os.path.abspath(__file__))
upper_dir = os.path.abspath(os.path.join(current_dir, ".."))

CUR_PATH = os.getcwd()
current_time = datetime.datetime.now().strftime("%Y-%m-%d-%H-%M-%S")

COLORS = {
    'DEBUG': '\033[36m',  # 青色
    'INFO': '\033[32m',  # 绿色
    'WARNING': '\033[33m',  # 黄色
    'ERROR': '\033[31m',  # 红色
    'CRITICAL': '\033[31;1m',  # 红色加粗
    'RESET': '\033[0m'  # 重置颜色
}


def singleton(cls):
    instances = {}

    @functools.wraps(cls)
    def get_instance(*args, **kwargs):
        if cls not in instances:
            instances[cls] = cls(*args, **kwargs)
        return instances[cls]
    return get_instance


@singleton
class Logger(logging.Logger):
    """ 日志文本类 """

    def __init__(self, name=None, level=logging.DEBUG):
        super().__init__(name, level)
        self.log_path = os.path.join(upper_dir, "log")
        os.makedirs(self.log_path, exist_ok=True)
        self.file = os.path.join(self.log_path, 'memscan-' + current_time + ".txt")
        fmt = "%(asctime)s %(levelname)s %(filename)s(line:%(lineno)d): %(message)s"
        formatter = logging.Formatter(fmt)

        # 控制台处理器
        console_handler = logging.StreamHandler()
        console_handler.setLevel(level)
        console_handler.setFormatter(ColoredFormatter(fmt, datefmt='%Y-%m-%d %H:%M:%S'))

        # 文件处理器
        file_handler = logging.FileHandler(filename=self.file, encoding="utf-8", delay=False)
        file_handler.setLevel(level)
        file_handler.setFormatter(formatter)

        # 避免重复添加处理器
        if not self.hasHandlers():
            self.addHandler(console_handler)
            self.addHandler(file_handler)

class ColoredFormatter(logging.Formatter):
    def format(self, record):
        message = super().format(record)
        colored_message = f"{COLORS.get(record.levelname, '')}{record.message}{COLORS['RESET']}"
        return message.replace(record.message, colored_message)


# 用来存放内存页大小
PAGE_SIZE = 0
# 出现UE该位置goon，继续扫描
CYCLE = None
# 存放配置的
MEM_CONF_DICT = {}
# 用于子进程和主进程通信的变量
PROCESS_SIGUSR1 = None
# 存放进程数量的队列，每执行完推入一个true
PROCESS_QUEUE = None
# 锁文件的文件句柄
FILE_F = None

# hci和内核自带的用于控制系统不宕机的参数
HCI_PANIC = "/sys/module/mce/parameters/panic_in_memory_uc"
# 存放需要导入模块以及相关命令文件的路径
ROOT_PATH = f"{upper_dir}/modules"
# 存放已经隔离的地址文件
POISON_ADDR = f"{upper_dir}/log/poison_addr"
# 用于控制是否修改宕机参数
PANIC_PARAM = "False"
# 是否进行写测试
WRITE_TEST = "False"
# 地址写入测试的内容list
WRITE_CONTENT = "0xff00ff00 0x00ff00ff 0xaaaaaaaa " \
                "0x55555555 0x00000000 0xffffffff"


logger = Logger()


def init_process_monitor():
    """
    用于监控子进程异常
    :return:
    """
    global PROCESS_SIGUSR1
    global PROCESS_QUEUE

    PROCESS_SIGUSR1 = 0
    PROCESS_QUEUE = Queue()


# def init_file_lock():
#     """
#     对文件进行上锁以及写主进程pid到文件
#     :return:
#     """
#     global FILE_F
#     lock_file = "/var/run/kk_eccmem.pid.lock"
#     if not os.path.exists(lock_file):
#         os.mknod(lock_file)
#     FILE_F = open(lock_file, "r")
#     fcntl.flock(FILE_F, fcntl.LOCK_EX)
#     # 写主进程的pid到文件
#     with open("/var/run/kk_eccmem.pid", "w") as f:
#         pid = str(os.getpid())
#         f.write(pid)
#         f.close()
def init_file_lock():
    """
    对文件进行上锁以及写主进程pid到文件
    :return: 成功返回True，失败返回False
    """
    global FILE_F
    
    lock_file = "/var/run/kk_eccmem.pid.lock"
    pid_file = "/var/run/kk_eccmem.pid"
    
    try:
        # 确保/var/run目录存在
        os.makedirs("/var/run", mode=0o755, exist_ok=True)
        
        # 创建锁文件(如果不存在)
        if not os.path.exists(lock_file):
            with open(lock_file, 'w') as f:
                pass  # 只创建空文件
        
        # 获取文件锁
        FILE_F = open(lock_file, 'r+')
        try:
            fcntl.flock(FILE_F, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            logger.error("无法获取文件锁，可能已有实例在运行")
            FILE_F.close()
            return False
        
        # 写入PID文件
        with open(pid_file, 'w') as f:
            f.write(str(os.getpid()))
        
        return True
        
    except PermissionError as e:
        logger.error(f"权限不足: {str(e)}")
        if 'FILE_F' in globals() and FILE_F:
            FILE_F.close()
        return False
    except Exception as e:
        logger.error(f"初始化文件锁失败: {str(e)}")
        if 'FILE_F' in globals() and FILE_F:
            FILE_F.close()
        return False

def release_file_lock():
    global FILE_F
    if FILE_F:
        fcntl.flock(FILE_F, fcntl.LOCK_UN)
        FILE_F.close()
        FILE_F = None

atexit.register(release_file_lock)

def init_mem_conf():
    """
    初始化配置
    :return:
    """
    conf_file = f'{upper_dir}/eccmem.conf'
    # 解析配置文件
    config = configparser.ConfigParser()
    config.read(conf_file)
    # 用来获取配置文件的conf参数
    mem_conf_dict = dict(config.items("mem_scan"))
    mem_conf_dict = conf_check(mem_conf_dict)
    return mem_conf_dict


def conf_check(mem_conf_dict):
    """
    对conf进行参数有效性检查
    :param mem_conf_dict:
    :return:
    """
    temp_dict = {}
    try:
        scan_time = int(mem_conf_dict["scan_time"])
        if (scan_time > 100) or (scan_time < 0):
            logger.error("scan_time 值 %s 超过 100! 请设置 [0, 100]" % (scan_time))
            temp_dict["scan_time"] = 1
        else:
            temp_dict["scan_time"] = scan_time
    except (ValueError, KeyError) as error:
        logger.error("conf param failed %s" % error)
        temp_dict["scan_time"] = 1

    try:
        threshold = int(mem_conf_dict["threshold"])
        if (threshold > 3) or (threshold < 0):
            logger.error("config %s value over!" % (threshold))
            temp_dict["threshold"] = 2
        else:
            temp_dict["threshold"] = threshold
    except (ValueError, KeyError) as error:
        logger.error("conf param failed %s" % error)
        temp_dict["threshold"] = 2
    return temp_dict


def get_mem_conf():
    """
    获取配置
    :return:
    """
    global MEM_CONF_DICT
    if not MEM_CONF_DICT:
        MEM_CONF_DICT = init_mem_conf()
    return MEM_CONF_DICT




