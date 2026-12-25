#!/usr/bin/env python3
# # -*- coding: utf-8 -*-
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-23 10:20
#
# Filename: parser.py
#
# Description: 
#
# =============================================================================
"""

import argparse
import subprocess


def execute_cmd(cmd):
    """
    执行命令行
    :param cmd:
    :return:
    """
    # show_info_message('Exec Command: ' + cmd)
    code, value = subprocess.getstatusoutput(cmd)
    return code, value


class SubhealthParser():
    """解析器类"""

    def __init__(self, usage):
        self.parser = argparse.ArgumentParser(
            usage=usage, formatter_class=argparse.RawTextHelpFormatter)

    def fill_mem_scan_parser(self):
        """
        idl_client参数解析器
        :param parser:
        :return:
        """
        # 进程数
        _, msg = execute_cmd('grep -i ^processor /proc/cpuinfo | wc -l')
        core = int(msg.strip()) * 2
        self.parser.add_argument(
            '--p_num', 
            type=int, 
            default=core,
            help='process num.(default 2*core)'
        )
                                 
        self.parser.add_argument(
            '--always', 
            type=bool, 
            default=True,
            help='一直循环扫描内存， 默认 False， 如果为 True, 将一直运行'
        )
        
        self.parser.add_argument(
            '--runtime', 
            type=int, 
            default=0,
            help='设置执行时间, 默认 0 秒, 表示扫描一轮自动停止'
        )

    def parser_properties(self):
        """
        解析内容
        :return:
        """
        args = self.parser.parse_args()
        # parser形式转字典
        args = args.__dict__
        return args


def parser_generator():
    """
    解析器生成
    :param classify:
    :return:
    """
    # 创建parser实例
    instance = SubhealthParser('subhealth_detect_platform')
    instance.fill_mem_scan_parser()
    return instance.parser_properties()
