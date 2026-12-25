#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-23 10:20
#
# Filename: mem_region.py
#
# Description: 去除保留区入口
#
# =============================================================================
"""
import psutil
import logging
from libcommon.config import logger


def get_mem_info():
    """
    获取物理内存分布信息
    :return:
    """
    get_mem_path = "/proc/iomem"
    # 对文件打开并写入读取到的值
    try:
        f = open(get_mem_path, 'r')
        # 遍历每一行，将值添加
        temp_list = f.readlines()
        return temp_list
    except IOError as error:
        logger.error(error)
        raise error


def get_memory_region():
    """
    去除保留区的函数主入口
    :return: 除了保留区之外的系统能够范围的区域
    """
    # 存放扫描区间的结果列表
    mem_region = []
    # 获取物理内存信息表
    region_list = get_mem_info()
    # 获取总内存大小
    mem_total = psutil.virtual_memory().total
    # 起始内存0x100000000
    mem_head = 0x100000000
    # 遍历每一个内存区域
    hex_vert = 16
    for region in region_list:
        # 如果以空格开头表明为树的子结构，不进行处理
        if region.startswith(" "):
            continue
        # 对每一个区域进行过滤，去掉区域的注释及多余部分，
        # 例如00001000-0009fbff : System RAM变成00001000-0009fbff
        try:
            region_filter = region.split(":")[0].strip()
            # 取出区域的开始，如00001000
            region_start = region_filter.split("-")[0]
            # 取出区域的结束，如0009fbff
            region_end = region_filter.split("-")[1]
            # 对于范围处于扫描范围中间，则采取起始地址对齐处理
            if int(region_start, hex_vert) < mem_head < \
                    int(region_end, hex_vert):
                region_start = str(mem_head)
            # 否则如果结束地址小于规定起始地址采取跳过处理
            elif mem_head > int(region_end, hex_vert):
                continue
            # 如果开始的值大于总内存大小，则跳过，iomem可能会把硬盘地址也放进去，就会超出内存
            if int(region_start, hex_vert) > mem_total:
                continue
        except IndexError as error:
            logger.error(error)
            continue
        mem_region.append("0x%s-0x%s" % (region_start, region_end))
    logger.info("mem_region : %s" % (mem_region))
    return mem_region

