#!/usr/bin/env python3
# coding:utf-8
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-23 10:20
#
# Filename: memtester_malloc.py
#
# Description: 内存扫描入口
#
# =============================================================================
"""

import signal
import time
import psutil
import logging
import os
from multiprocessing import Pool
from libcommon import cmder
from libcommon.config import logger




def child_func(run_cmd):
    """
    子进程函数的构造，用于在主进程中执行
    :param run_cmd:
    :return:
    """
    cmder.shell_execute(run_cmd)
    logger.info("%s execute done" % (run_cmd))


def process_scan(run_cmd_list, p_num):
    """
    采用多进程方式扫描
    :param run_cmd_list:
    :param p_num:
    :return:
    """
    try:
        start = time.time()
        process = None
        if not run_cmd_list:
            print("run_cmd_list is %s" % (run_cmd_list))
        else:
            # 根据进程数申请进程池
            process = Pool(p_num)
            # 遍历cmd推进执行函数中
            for run_cmd in run_cmd_list:
                # 循环执行子进程
                process.apply_async(child_func, args=(run_cmd,))
            # 等待结束
            process.close()
            process.join()
            end = time.time()
            # 用于以几时几分几秒格式计算输出
            minuate, second = divmod(end - start, 60)
            hour, minuate = divmod(minuate, 60)
            logger.info("start : %s end : %s total time : %s "
                            "--%02dh:%02dm:%02ds" % (
                                start, end, str(end - start), hour, minuate,
                                second))
    except KeyboardInterrupt:
        logger.warning("[主进程] 收到中断信号，终止 memtester 扫描进程...")
        if process:
            process.terminate()
        raise  # Re-raise to allow upper level handling
        
    except Exception as e:
        logger.error(f"Unexpected error in process_scan: {str(e)}", exc_info=True)
        if process:
            process.terminate()
        raise

def memtester(p_num, scan_time):
    mem_free = psutil.virtual_memory().free
    file_path = os.path.split(os.path.realpath(__file__))[0]
    temp_list = []
    mem_free = mem_free * 0.8
    region = int(mem_free // p_num)
    remain = int(mem_free % p_num)
    for mem_start in range(p_num):
        pcmd = ["%s/memtester" % (file_path),
                "%sB" % (region),
                "%s" % (scan_time)]
        logger.info(pcmd)
        temp_list.append(pcmd)
    if remain != 0:
        pcmd = ["%s/memtester" % (file_path),
                "%sB" % (remain),
                "%s" % (scan_time)]
        temp_list.append(pcmd)
    return temp_list


