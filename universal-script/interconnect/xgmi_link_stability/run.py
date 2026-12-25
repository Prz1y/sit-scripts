#!/usr/bin/python3
# -*- coding: utf-8 -*-
# @Time : 2024/7/8
# @Author : sunyc1
import argparse
import os
import shutil
import sys
import re
import datetime
import time
from SITLib.utils import show_info_messages, execute_cmd, get_hwmonitor, \
    get_machine_check, do_machine_check, show_fail_messages, run_command, \
    write_logs, diff_machine_check, is_lmbench_installed, is_numactl_installed, count_time, \
    get_node_bind, get_mem_bind, get_split_by_LF, get_config, get_test_section
from multiprocessing import Process
from itertools import combinations

__version__ = "2.0"
XGMI = '''
    ____  _________________  ___________       _____________                               
    __  |/ /__  ____/___   |/  /____  _/       __  ___/__  /______________ ________________
    __    / _  / __  __  /|_/ /  __  /         _____ \ _  __/__  ___/_  _ \__  ___/__  ___/
    _    |  / /_/ /  _  /  / /  __/ /          ____/ / / /_  _  /    /  __/_(__  ) _(__  ) 
    /_/|_|  \____/   /_/  /_/   /___/          /____/  \__/  /_/     \___/ /____/  /____/  

'''
CUR_PATH = os.getcwd()
LIB_PATH = os.path.join(CUR_PATH, "SITLib")
STRESS_PATH = os.path.join(CUR_PATH, "Stress")
LOG_PATH = os.path.join(CUR_PATH, "log")
MACHINE_CHECK_PATH = os.path.join(CUR_PATH, "MachineCheck")
STRESS_APP_TEST_PATH = os.path.join(CUR_PATH, "stressapptest-1.0.9")
RAW_LOG = os.path.join(LOG_PATH, "RawLog")
TEST_ERROR_LOG = os.path.join(LOG_PATH, "TestErrorLog")
RESULT_LOG = os.path.join(LOG_PATH, "ResultLog")
MACHINE_CHECK_LOG = os.path.join(RAW_LOG, "MachineCheckLog")
MESSAGE_RECORD_LOG = os.path.join(MACHINE_CHECK_LOG, "MessagesRecord")
SMART_ERROR_LOG = os.path.join(MACHINE_CHECK_LOG, "SmartError")
SYSTEM_LOG = os.path.join(RAW_LOG, "SystemLog")
BMC_LOG = os.path.join(RAW_LOG, "BMCLog")


class RunXGMI:
    """This is the main class for xgmi stress"""

    def __init__(self):

        self.initialize_instance_vars()
        self.parse_command_line_args(
            argparse.ArgumentParser(description="Configurable XGMI",
                                    usage="XGMI Tool"))

        print(XGMI)

        self.check_for_requirements()

    def initialize_instance_vars(self):
        """
        初始化变量
        :return:
        """
        self.runtime = 43200
        self.percentage = 0.94

        # self.test_tool = os.path.join(LIB_PATH, "lmbench3", "bin", "x86_64-linux-gnu","bw_mem")
        self.test_tool = os.path.join(STRESS_APP_TEST_PATH, "src", "stressapptest")

        #self.combination_list = self.get_combinations()

    def check_for_requirements(self):
        """检查运行条件
        """
        show_info_messages("Checking for requirements...")


        if not os.path.isdir(STRESS_APP_TEST_PATH):

            execute_cmd('''tar -xvf {}/stressapptest-1.0.9.tar'''.format(LIB_PATH))
            flag_suse = execute_cmd('''grep SUSE /etc/issue''')[1]
            if flag_suse:
                execute_cmd('''sed -i 's/-Wno-psabi//' {}/stressapptest-1.0.9/Makefile'''.format(CUR_PATH))
                execute_cmd('''sed -i 's/-Wno-psabi//' {}/stressapptest-1.0.9/src/Makefile'''.format(CUR_PATH))

        os.chdir(CUR_PATH)

    def parse_command_line_args(self, parser):
        """
        参数解析
        :param parser:
        :return:
        """
        # add arguments:
        parser.add_argument(
            "--version", "-v", action="store_true", help="report version and then exit"
        )

        parser.add_argument(
            "--runtime",
            "-t",
            type=int,
            help="set runtime (default is 43200)."
        )
        parser.add_argument(
            "--percentage",
            "-p",
            type=float,
            help="percentage of memory used (default is 0.94)."
        )

        # read arguments from command line:
        args = parser.parse_args()
        if args.version:
            print(XGMI)
            print()
            print("Run unsafety AC stress version: " + __version__)
            sys.exit(0)
        if args.runtime:
            self.runtime = args.runtime
            print("Commmand line argument supplied: runtime is {}.".format(self.runtime))
        if args.percentage:
            self.percentage = args.percentage
            print("Commmand line argument supplied: percentage is {}.".format(self.percentage))


    def prepare_directory(self):
        """
        准备日志文件夹
        :return:
        """
        show_info_messages("prepare directory")
        cycle_time_file = os.path.join(LOG_PATH, "loop_time.log")
        execute_cmd("rm -rf {}".format(LOG_PATH))
        execute_cmd("mkdir -p {}/".format(LOG_PATH))
        execute_cmd("mkdir -p {}/".format(RAW_LOG))
        execute_cmd("mkdir -p {}/".format(SYSTEM_LOG))
        execute_cmd("mkdir -p {}/".format(BMC_LOG))
        execute_cmd("mkdir -p {}/".format(TEST_ERROR_LOG))
        execute_cmd("mkdir -p {}/".format(RESULT_LOG))
        # current_time = datetime.datetime.now().strftime("%Y-%m-%d_%H:%M:%S")
        # write_logs(
        #     cycle_time_file,
        #     "{0:<10}{1:<22}{2:<10}".format("loop", "time", "stress_time"))
        # write_logs(cycle_time_file,
        #            "{0:<10}{1:<22}{2:<10}".format("0", current_time, " "))

    def hardware_monitor(self):
        """
        硬件监控
        [V2.x reserved] run() 不调用此方法；预留供未来启用 HwMonitor 监控
        :return:
        """
        get_hwmonitor()
        hw_monitor_path = os.path.join(CUR_PATH, "HwMonitor")
        os.chdir(hw_monitor_path)
        execute_cmd('''python3 main.py -r {} -m linpack'''.format(self.runtime))

    def clear_log(self):
        """
        清除日志
        :return:
        """
        show_info_messages("clear logs")
        if os.path.isfile("/var/log/messages"):
            execute_cmd("cat /dev/null > /var/log/messages")
        elif os.path.isfile("/var/log/syslog"):
            execute_cmd("cat /dev/null > /var/log/syslog")
        elif shutil.which("journalctl"):
            execute_cmd("journalctl --rotate && journalctl --vacuum-time=1s")
        execute_cmd("cat /dev/null > /var/log/dmesg")
        execute_cmd("cat /dev/null > /var/log/mcelog")
        execute_cmd("dmesg -c")
        execute_cmd("ipmitool sel clear")
        execute_cmd("rm -rf {}".format(LOG_PATH))

    def collect_log(self):
        """collect log"""
        show_info_messages("collect system log")

        if os.path.isfile("/var/log/messages"):
            execute_cmd('''cat /var/log/messages >> {}/messages.log'''.format(SYSTEM_LOG))
        elif os.path.isfile("/var/log/syslog"):
            execute_cmd('''cat /var/log/syslog >> {}/messages.log'''.format(SYSTEM_LOG))
        elif shutil.which("journalctl"):
            execute_cmd('''journalctl --no-pager -o short-traditional >> {}/messages.log'''.format(SYSTEM_LOG))
        execute_cmd('''dmesg >> {}/dmesg.log'''.format(SYSTEM_LOG))
        execute_cmd('''ipmitool sel elist >> {}/sel.log'''.format(SYSTEM_LOG))
        os.chdir(LIB_PATH)
        run_command('''python3 black_white.py''')
        os.chdir(CUR_PATH)

    def run_xgmi(self):
        """
        执行node间内存带宽测试
        :return:
        """

        result_log = os.path.join(RESULT_LOG, "StressAppTest.log")
        free_memory = execute_cmd("cat /proc/meminfo |grep -i 'MemFree' |awk '{print $2}'")
        free_memory = int(free_memory[1]) // 1024

        user_memory = int(free_memory * self.percentage)
        if user_memory > 5120:
            user_memory = free_memory - 5120
            show_info_messages(f"Now free memory is {free_memory} M, the size of memory you choose to use is [{free_memory} - 5120 = {user_memory} M]")
        else:
            show_info_messages(f"Now free memory is {free_memory} M, the size of memory you choose to use is [{self.percentage} * {free_memory} = {user_memory} M]")
        cmd = '''{} -s {} -M {} --remote_numa |tee -a {}'''.format(self.test_tool, self.runtime,user_memory,result_log)
        show_info_messages(cmd)
        run_command(cmd)

    def get_combinations(self):
        """
        按项目主板 CPU 互联拓扑生成测试 node 组合
        [V2.x reserved] run() 不调用此方法；需在 config.ini [ENV] SpecifyTestNode=yes 启用
        :return: list of (node_a, node_b) tuple
        """
        cpu_node_list = get_node_bind()
        # print(cpu_node_list)
        # mem_node_list = get_mem_bind()
        combination_list = []
        length = len(cpu_node_list)

        socket_num = execute_cmd('''lscpu|grep -iE "^Socket\(s\):|^座："|awk '{print $NF}' ''')[1]
        if socket_num == "1":
            show_fail_messages("Single CPU not support, so exit")
            sys.exit(1)

        socket_per_node = length // int(socket_num)
        tmp_node_list = []
        specify_node_cfg = get_config("ENV", "SpecifyTestNode")
        if specify_node_cfg and re.search("yes", specify_node_cfg, re.IGNORECASE):

            tmp_all_nodes = []
            sections = get_test_section()
            for section in sections:
                tmp_node_list.append([i.strip() for i in get_config(section, "TestNode").split(",") if i.strip()])
                tmp_all_nodes += [i.strip() for i in get_config(section, "TestNode").split(",") if i.strip()]

            is_subset = all(node in cpu_node_list for node in tmp_all_nodes)
            if not is_subset:
                show_fail_messages(f"Specify node not in {cpu_node_list},so exit")
                sys.exit(1)
            # 遍历所有可能的列表对

        else:

            for i in range(0, length, socket_per_node):
                tmp_node_list.append(cpu_node_list[i:i + socket_per_node])
                # left_list=cpu_node_list[i:i+socket_per_node]
                # right_list=cpu_node_list[i+socket_per_node:]
                # for left in left_list:
                #     for right in right_list:
                #         combination_list.append((left,right))
        combination_set = set()
        for (list_a, list_b) in combinations(tmp_node_list, 2):
            # 遍历每个列表对中的元素组合
            for item_a in list_a:
                for item_b in list_b:
                    # 使用 tuple 并排序后存入集合，去除 (a,b) 和 (b,a) 重复情况
                    combination_set.add(tuple(sorted((item_a, item_b))))

        combination_list = list(combination_set)
        return combination_list


    def run(self):
        """
        run
        :return:
        """
        self.clear_log()
        self.prepare_directory()

        self.run_xgmi()

        self.collect_log()


if __name__ == '__main__':
    xgmi = RunXGMI()
    xgmi.run()
