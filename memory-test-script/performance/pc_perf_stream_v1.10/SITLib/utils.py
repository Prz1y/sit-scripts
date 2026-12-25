#!/usr/bin/python3
# -*- coding: utf-8 -*-
# @Time : 2023/8/8 10:36
# @Author : Deming Lee
import configparser
import os
import re
import subprocess
import sys
import time
import csv

SVN_IP = os.environ.get("SIT_SVN_IP", "svn.example.internal")
CUR_PATH = os.path.split(os.path.realpath(__file__))[0]
UPPER_PATH = os.path.abspath(os.path.join(CUR_PATH, ".."))

RED = '\033[1;31m'
GREEN = '\033[1;32m'
ORANGE = '\033[1;33m'
END_COLOR = '\033[0m'


def show_item(key, value):
    """
    打印key, value信息
    :param key:
    :param value:
    :return:
    """
    print('{:<25}\t\t\t\t{}'.format(key, value))


def get_split_by_LF(text):
    """
    以换行符换行
    :param text:
    :return:
    """
    return [i.strip() for i in text.split('\n') if i.strip()]


def write_logs(filename, messages):
    """
    将日志写入指定文件
    :param filename:
    :param messages:
    :return:
    """
    with open(filename, mode="a", encoding="utf-8") as fp:
        fp.write("{}\n".format(messages))


def execute_cmd(cmd):
    """
    执行命令行
    :param cmd:
    :return:
    """
    code, value = subprocess.getstatusoutput(cmd)
    return code, value


def run_command(command):
    """
    通过os.system运行指令
    :param command:
    :return:
    """
    os.system(command)


def show_info_messages(messages):
    """
    打印正常信息
    :param messages:
    :return:
    """
    print("current time: {} \033[0;32m {} \033[0m".format(time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def show_fail_messages(messages):
    """
    打印正常信息
    :param messages:
    :return:
    """
    print("current time: {} \033[0;33m {} \033[0m".format(time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def show_warn_messages(messages):
    """
    打印警告信息
    :param messages:
    :return:
    """
    print("current time: {} \033[0;31m {} \033[0m".format(time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def get_node_cpus():
    """
    获取node下对应的cpus
    :return:
    """
    total_node_cpus = execute_cmd('''numactl -H | grep "node .* cpus" ''')[1]
    return_map = {}
    for i in get_split_by_LF(total_node_cpus):
        nbr_of_node = i.split(" ")[1].strip()
        cpus = i.split(":")[1].strip()
        return_map[nbr_of_node] = cpus
    return return_map


def get_node_bind():
    """
    获取node bind
    :return:
    """
    return execute_cmd(
        '''numactl --show | awk '/nodebind:/ {split($0,arr,":");print arr[2]}' ''')[1].strip().split()


def get_mem_bind():
    """
    获取mem bind
    :return:
    """
    return execute_cmd(
        '''numactl --show | awk '/membind:/ {split($0,arr,":");print arr[2]}' ''')[1].strip().split()


def get_mem_num():
    """获取主通道内存数
    """
    num = 0
    memory_info = execute_cmd('''dmidecode -t memory ''')[1]
    for i in memory_info.split("\n\n"):
        if "Size" not in i:
            continue
        locator = execute_cmd(f'''echo "{i}" | grep "^[[:space:]]Locator:" ''')[1]
        if locator[-1] == "1":
            continue
        size = execute_cmd(f'''echo "{i}" | grep "^[[:space:]]Size:" ''')[1]
        if "No" in size:
            continue
        num += 1
    return num


def get_node_memory_num(node):
    """获取node下内存的数量

    Args:
        node (_type_): _description_

    Returns:
        _type_: _description_
    """
    memory_size = execute_cmd('''dmidecode -t memory | ''' \
                              '''grep "^[[:space:]]*Size:" | grep -v No ''' \
                              '''| uniq ''')[1]
    if "GB" in memory_size:
        memory_size=execute_cmd(f'''echo "{memory_size}" | awk '{{print $2}}' ''')[1]
        memory_size = int(memory_size) * 1024
    else:
        memory_size=execute_cmd(f'''echo "{memory_size}" | awk '{{print $2}}' ''')[1]
        memory_size = int(memory_size)

    node_size = execute_cmd(f'''numactl -H | grep "node {node} size" ''' \
                            '''| awk '{{print $4}}' ''')[1]
    memory_num = round(float(node_size) / memory_size)
    print(node_size)
    print(memory_num)
    return memory_num

def get_omp_affinity(dpc_1=False):
    """均匀取有内存的node下核心

    Returns:
        _type_: _description_
    """
    return_str = ""
    node_map = get_node_cpus()
    for key, value in node_map.items():
        value_list = value.split(" ")
        if dpc_1:
            memory_num = int(dpc_1 / get_node_num())
        else:
            memory_num = get_node_memory_num(key)
        if int(memory_num) == 0:
            continue
        step = int(len(value_list) / memory_num)
        for i in range(memory_num):
            tmp_str = value_list[i * step]
            return_str += tmp_str + " "
    return return_str


def get_total_memory_num():
    """获取所有的内存数量
    """
    num = execute_cmd('''dmidecode -t memory | ''' \
                      '''grep "^[[:space:]]*Size:" | wc -l ''')[1]
    return int(num)


def get_present_memory_num():
    """获取在位的内存数量
    """
    num = execute_cmd('''dmidecode -t memory | ''' \
                      '''grep "^[[:space:]]*Size:" | grep -v No | wc -l ''')[1]
    return int(num)


def is_2_dpc():
    locator = execute_cmd('''dmidecode -t memory | ''' \
                          '''grep "^[[:space:]]*Locator:" ''')[1]
    if "A0" in locator and "A1" in locator:
        return True
    else:
        return False

def get_node_num():
    num = execute_cmd('''numactl -H | awk '/available/ {print $2}' ''')[1]
    return int(num)
