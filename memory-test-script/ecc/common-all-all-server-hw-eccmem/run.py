#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-24 11:05
#
# Filename: memscan.py
#
# Description: 内存扫描入口
#
# =============================================================================
"""
import os
import signal
import time
import sys
import multiprocessing

from memscan import access_memory
from libcommon.parser import parser_generator
from memscan import mem_region
from memscan import memtester_malloc
from libcommon import config as cfg
from libcommon.config import logger

version = '1.2'


# def handle_exception(exc_type, exc_value, exc_traceback):
#     if issubclass(exc_type, KeyboardInterrupt):
#         logger.warning("[用户中断，终止所有进程...]")
#         return
#     sys.__excepthook__(exc_type, exc_value, exc_traceback)

# sys.excepthook = handle_exception


def init():
    logger.info(f'[eccmem tool version: {version}]')
    cfg.init_file_lock()
    # 初始化配置文件
    conf_dict = cfg.get_mem_conf()
    # 初始化监控子进程的变量
    cfg.init_process_monitor()
    if not conf_dict:
        raise ValueError("config init failed！")

    scan_time = int(conf_dict["scan_time"])
    args_dict = parser_generator()
    # 跑 memtester
    logger.info(args_dict)
    return scan_time, args_dict


def run_scan_cycle(args_dict, scan_time):
    """执行扫描循环
    
    Args:
        args_dict: 参数字典，包含 runtime, always 等控制参数
        scan_time: memtester 的扫描次数
    """
    def run_main_process():
        """封装主进程运行逻辑"""
        process = multiprocessing.Process(
            target=main,
            kwargs={"scan_time": scan_time, "args_dict": args_dict}
        )
        process.start()
        return process

    scan_cycle = run_main_process()
    logger.info("[主进程] 启动扫描进程 (PID: %d)", scan_cycle.pid)
    
    try:
        start_time = time.time()
        
        if args_dict.get('always'):
            # 无限运行模式
            logger.warning("[主进程] 扫描程序将一直运行")
            while True:
                time.sleep(1)  # 防止CPU空转
                if not scan_cycle.is_alive():
                    logger.warning("[主进程] 扫描进程异常终止，重新启动...")
                    scan_cycle = run_main_process()
                    
        elif args_dict.get('runtime', 0) > 0:
            # 限时运行模式
            logger.info("[主进程] 扫描程序将在 %d 秒内运行", args_dict['runtime'])
            while time.time() - start_time <= args_dict['runtime']:
                time.sleep(1)
                if not scan_cycle.is_alive():
                    logger.info("[主进程] 扫描进程提前完成")
                    break
        else:
            # 单次运行模式
            logger.info("[主进程] 扫描程序单次运行")
            scan_cycle.join()
            
    except KeyboardInterrupt:
        logger.warning("[主进程] 收到中断信号，终止扫描进程...")
        os.killpg(os.getpgid(scan_cycle.pid), signal.SIGTERM)
    finally:
        if scan_cycle.is_alive():
            scan_cycle.terminate()
            scan_cycle.join()
        logger.info("[主进程] 扫描进程已终止")


def main(scan_time, args_dict):
    # 对文件上锁及写pid到文件
    logger.info("start run memtester")
    run_cmd_list = memtester_malloc.memtester(args_dict["p_num"], scan_time)
    memtester_malloc.process_scan(run_cmd_list, args_dict["p_num"] + 1)
    logger.info("stop run memtester")

    #跑我们的扫描工具
    # 传进的参数格式为args_dict = {"mem_start":'0x0',
    # "mem_end":'0x43fffffff',
    # "p_num":'3',"threshold":'2', scan_time:'2'}
    loop_time = 1
    # 循环扫描
    while True:
        if loop_time > scan_time:
            break
        # 出现UE后的循环扫描处理
        while True:
            logger.info("start run memscan")
            # cat /proc/iomem,返回物理地址空间list
            mem_region_list = mem_region.get_memory_region()
            # 扫描程序执行
            access_memory.mem_scan(args_dict, mem_region_list)
            logger.info("stop run memscan")
            loop_time += 1
            # 如果CYCLE为None，表明没有异常，退出, 如果有异常，
            # 子进程signal处理函数会将该值置goon，没有异常则不进行修改，
            # 默认None
            if cfg.CYCLE is None:
                logger.info("not find UE")
                break
            logger.warning("find UE，sleep 1 minutes， then restart")
            time.sleep(60)


if __name__ == '__main__':
    scan_time, args_dict = init()
    run_scan_cycle(args_dict, scan_time)
