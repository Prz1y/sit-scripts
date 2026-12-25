#!/usr/bin/python3
# -*- coding: utf-8 -*-
# @Time : 2023/8/8 10:05
# @Author : Deming Lee
import csv
import os
import random
import re
import sys
import time
import datetime
import argparse
from SITLib.utils import show_info_messages, run_command, execute_cmd, GREEN, END_COLOR, RED, get_node_cpus, \
    get_mem_bind, get_node_bind, get_mem_num, get_present_memory_num, get_omp_affinity, get_total_memory_num, \
        is_2_dpc

__version__ = "1.6"

HYGON_STREAM = '''       ________            ________                                                      
       ___  __ \______________  __/___________________ _________ __________________      
       __  /_/ /  _ \_  ___/_  /_ _  __ \_  ___/_  __ `__ \  __ `/_  __ \  ___/  _ \     
       _  ____//  __/  /   _  __/ / /_/ /  /   _  / / / / / /_/ /_  / / / /__ /  __/     
       /_/     \___//_/    /_/    \____//_/    /_/ /_/ /_/\__,_/ /_/ /_/\___/ \___/      
                                                                                         
______  __                                  ____________                               
___  / / /____  ________ _____________      __  ___/_  /__________________ _______ ___ 
__  /_/ /__  / / /_  __ `/  __ \_  __ \     _____ \_  __/_  ___/  _ \  __ `/_  __ `__ \\
_  __  / _  /_/ /_  /_/ // /_/ /  / / /     ____/ // /_ _  /   /  __/ /_/ /_  / / / / /
/_/ /_/  _\__, / _\__, / \____//_/ /_/      /____/ \__/ /_/    \___/\__,_/ /_/ /_/ /_/ 
         /____/  /____/                                                                '''

EOL = "\n"
CURRENT_TIME = datetime.datetime.now().strftime("%Y-%m-%d-%H-%M-%S")
CUR_PATH = os.getcwd()
LOG_PATH = os.path.join(CUR_PATH, "log", CURRENT_TIME)
LIB_PATH = os.path.join(CUR_PATH, "SITLib")


class RunHygonStream:
    """
    main class for running hygon stream
    """

    def __init__(self):
        self.initialize_instance_vars()
        self.check_for_requirements()
        self.parse_command_line_args(
            argparse.ArgumentParser(
                description="Configurable Hygon Stream"
            )
        )
        print(HYGON_STREAM)

    def initialize_instance_vars(self):
        """
        Initialize all instance variables
        :return:
        """
        os.environ["LANG"] = "en_US.UTF-8"
        self.loop = 3
        self.test_list = ["Copy", "Scale", "Add", "Triad"]
        self.single = False
        self.multi = False
        self.core_membind = False
        self.node_membind = False
        self.socket_membind = False
        self.bind_mode = False

    def check_for_requirements(self):
        """
        Verify that prerequisites are installed
        :return:
        """
        pass

    def parse_command_line_args(self, parser):
        """Parse the command line arguments"""
        # add arguments:
        parser.add_argument(
            "--version",
            "-v",
            action="store_true",
            help="report version and then exit"
        )
        parser.add_argument(
            "--single",
            "-si",
            action="store_true",
            help="set single core mode"
        )
        parser.add_argument(
            "--multi",
            "-mu",
            action="store_true",
            help="set multi core mode"
        )
        parser.add_argument(
            "--loop",
            "-l",
            help="total loop for averaging, default is 3, only for single and multi",
            type=int
        )
        parser.add_argument(
            "--core_membind",
            "-cm",
            action="store_true",
            help="set core membind mode"
        )
        parser.add_argument(
            "--node_membind",
            "-nm",
            action="store_true",
            help="set node membind mode"
        )
        parser.add_argument(
            "--socket_membind",
            "-sm",
            action="store_true",
            help="set socket membind mode"
        )
        parser.add_argument(
            "--bind_mode",
            "-bm",
            action="store_true",
            help="set bind mode"
        )

        # read arguments from command line:
        args = parser.parse_args()
        if args.version:
            print(HYGON_STREAM)
            print()
            print("Run Hygon Stream version: " + __version__)
            sys.exit(0)
        if args.single:
            self.single = True
            print("Commmand line argument supplied: single mode is appointed.")
        if args.multi:
            self.multi = True
            print("Commmand line argument supplied: multi mode is appointed.")
        if args.loop:
            self.loop = args.loop
            print("Commmand line argument supplied: loop is {}.".format(self.loop))
        if args.core_membind:
            self.core_membind = True
            print("Commmand line argument supplied: core membind mode is appointed.")
        if args.node_membind:
            self.node_membind = True
            print("Commmand line argument supplied: node membind mode is appointed.")
        if args.socket_membind:
            self.socket_membind = True
            print("Commmand line argument supplied: socket membind mode is appointed.")
        if args.bind_mode:
            self.bind_mode = True
            print("Commmand line argument supplied: bind mode is appointed.")

    def launch_multi_test(self):
        """
        whole machine multi test
        :return:
        """
        try:
            del os.environ['OMP_NUM_THREADS']
        except Exception as e:
            print(e)
        log_path = os.path.join(LOG_PATH, "multi")
        os.makedirs(log_path)
        show_info_messages("start multi stream test")
        mem_total = int(execute_cmd('''cat /proc/meminfo | awk '/MemTotal/ {print $2}' ''')[1])
        cpu_model=execute_cmd('''lscpu |grep -iE 'Model name|型号名称' ''')[1]
        if mem_total <= 8388608:
            test_tool = "stream.80M"
        elif cpu_model.find("Hygon 4")!=-1 or (("Hygon" in cpu_model) and (("74" in cpu_model) or ("54" in cpu_model) or ("34" in cpu_model))):
            if mem_total < 41943040:  # 40GB = 40*1024*1024KB
                test_tool = "stream.8"
            else:
                test_tool = "stream.2G"
        print(test_tool)
        for i in range(self.loop):
            run_command("echo loop {}: | tee -a {}/run.log".format(i, log_path))
            os.chdir(LIB_PATH)
            run_command('''./{} | sed 's/^/\t/' | tee -a {}/run.log'''.format(test_tool, log_path))
        os.chdir(CUR_PATH)
        exist_flag = execute_cmd('''cat {}/run.log | grep "Copy" '''.format(log_path))[1]
        if exist_flag:
            run_command('''echo "Sum Value:" | tee -a {}/run.log'''.format(log_path))
            sum_list = []
            for test_item in self.test_list:
                sum_value = execute_cmd('''cat {}/run.log | grep "{}" | awk ''' \
                                        ''' '{{sum+=$2}}END{{print sum}}' '''.format(log_path, test_item))[1]
                sum_list.append(float(sum_value))
                run_command(
                    '''echo "{}: {}" | sed 's/^/\t/' | tee -a {}/run.log'''.format(test_item, sum_value, log_path))
            run_command('''echo "Average Value:" | tee -a {}/run.log'''.format(log_path))
            for index, test_item in enumerate(self.test_list):
                average_value = round((sum_list[index] / float(self.loop)), 2)
                run_command(
                    '''echo "{}: {}" | sed 's/^/\t/' | tee -a {}/run.log'''.format(test_item, average_value, log_path))
            memory_frequency = execute_cmd('''dmidecode -t memory | grep -iE "Configured Memory Speed:|Configured Clock Speed:" | grep -v "Unknown" | uniq | awk '{print $4}' ''')[1]
            memory_number = get_mem_num()
            run_command('''echo "Summary:" | tee -a {}/run.log'''.format(log_path))
            theoretical_value = int(memory_frequency) * int(memory_number) * 8
            measured_value = round((sum_list[2] / float(self.loop)), 2)
            run_command(
                '''echo "Theoretical Value={}" | sed 's/^/\t/' | tee -a {}/run.log'''.format(theoretical_value,
                                                                                             log_path))
            run_command(
                '''echo "Measured Value={}" | sed 's/^/\t/' | tee -a {}/run.log'''.format(measured_value, log_path))
            efficiency = round(measured_value / float(theoretical_value), 2)
            run_command(
                '''echo "Efficiency={}%" | sed 's/^/\t/' | tee -a {}/run.log'''.format(efficiency * 100, log_path))
            if efficiency >= 0.6:
                run_command('''echo -e "{} PASS {}" | tee -a {}/run.log'''.format(GREEN, END_COLOR, log_path))
            else:
                run_command('''echo -e "{} FAIL {}" | tee -a {}/run.log'''.format(RED, END_COLOR, log_path))

    def launch_single_test(self):
        """
        whole machine single test
        :return:
        """
        log_path = os.path.join(LOG_PATH, "single")
        os.makedirs(log_path)
        show_info_messages("start single stream test")
        os.environ['OMP_NUM_THREADS'] = "1"
        mem_total = int(execute_cmd('''cat /proc/meminfo | awk '/MemTotal/ {print $2}' ''')[1])
        if mem_total <= 8388608:
            test_tool = "stream.80M"
        else:
            test_tool = "stream.8"
        for i in range(self.loop):
            run_command("echo loop {}: | tee -a {}/run.log".format(i, log_path))
            os.chdir(LIB_PATH)
            run_command('''./{} | sed 's/^/\t/' | tee -a {}/run.log'''.format(test_tool, log_path))
        os.chdir(CUR_PATH)
        exist_flag = execute_cmd('''cat {}/run.log | grep "Copy" '''.format(log_path))[1]
        if exist_flag:
            run_command('''echo "Sum Value:" | tee -a {}/run.log'''.format(log_path))
            sum_list = []
            for test_item in self.test_list:
                sum_value = execute_cmd('''cat {}/run.log | grep "{}" | awk ''' \
                                        ''' '{{sum+=$2}}END{{print sum}}' '''.format(log_path, test_item))[1]
                sum_list.append(float(sum_value))
                run_command(
                    '''echo "{}: {}" | sed 's/^/\t/' | tee -a {}/run.log'''.format(test_item, sum_value, log_path))
            run_command('''echo "Average Value:" | tee -a {}/run.log'''.format(log_path))
            for index, test_item in enumerate(self.test_list):
                average_value = round((sum_list[index] / float(self.loop)), 2)
                run_command(
                    '''echo "{}: {}" | sed 's/^/\t/' | tee -a {}/run.log'''.format(test_item, average_value, log_path))
        del os.environ['OMP_NUM_THREADS']


    def launch_core_membind_test(self):
        """
        core membind test
        :return:
        """
        os.chdir(LIB_PATH)
        log_path = os.path.join(LOG_PATH, "core_membind")
        os.makedirs(log_path)
        result_map = {}
        mem_bind_list = get_mem_bind()
        for key, value in get_node_cpus().items():
            cpu_bind = random.choice(value.split())
            result_map[cpu_bind] = {}
            copy_value_list = []
            scale_value_list = []
            add_value_list = []
            triad_value_list = []
            for mem_bind in mem_bind_list:
                command = "numactl -C {} -m {} ./stream.8 ".format(cpu_bind, mem_bind)
                show_info_messages(command)
                result = execute_cmd(command)[1]
                execute_cmd('''echo "{}" >> {}/core_membind.log'''.format(command, log_path))
                execute_cmd('''echo "{}" | sed 's/^/\t/' >> {}/core_membind.log'''.format(result, log_path))
                copy_value = execute_cmd('''echo "{}" | awk '/Copy:/ {{print $2}}' '''.format(result))[1]
                scale_value = execute_cmd('''echo "{}" | awk '/Scale:/ {{print $2}}' '''.format(result))[1]
                add_value = execute_cmd('''echo "{}" | awk '/Add:/ {{print $2}}' '''.format(result))[1]
                triad_value = execute_cmd('''echo "{}" | awk '/Triad:/ {{print $2}}' '''.format(result))[1]
                copy_value_list.append(copy_value)
                scale_value_list.append(scale_value)
                add_value_list.append(add_value)
                triad_value_list.append(triad_value)
            result_map[cpu_bind]["Copy"] = copy_value_list
            result_map[cpu_bind]["Scale"] = scale_value_list
            result_map[cpu_bind]["Add"] = add_value_list
            result_map[cpu_bind]["Triad"] = triad_value_list
        os.chdir(CUR_PATH)
        title_name = "cpus"
        for mem_bind in mem_bind_list:
            title_name += "\t\t" + "Node" + mem_bind
        for j in self.test_list:
            execute_cmd('''echo "{}" > {}/{}_core_membind.log '''.format(title_name, log_path, j.lower()))
            for key, value in result_map.items():
                line_name = key
                for k in value[j]:
                    line_name += "\t\t" + k
                execute_cmd('''echo "{}" >> {}/{}_core_membind.log '''.format(line_name, log_path, j.lower()))

    def launch_node_membind_test(self):
        """
        node membind test
        :return:
        """
        os.chdir(LIB_PATH)
        log_path = os.path.join(LOG_PATH, "node_membind")
        os.makedirs(log_path)
        result_map = {}
        node_bind_list = get_node_bind()
        mem_bind_list = get_mem_bind()
        for node_bind in node_bind_list:
            result_map[node_bind] = {}
            copy_value_list = []
            scale_value_list = []
            add_value_list = []
            triad_value_list = []
            for mem_bind in mem_bind_list:
                command = "numactl -N {} -m {} ./stream.8 ".format(node_bind, mem_bind)
                show_info_messages(command)
                result = execute_cmd(command)[1]
                execute_cmd('''echo "{}" >> {}/node_membind.log'''.format(command, log_path))
                execute_cmd('''echo "{}" | sed 's/^/\t/' >> {}/node_membind.log'''.format(result, log_path))
                copy_value = execute_cmd('''echo "{}" | awk '/Copy:/ {{print $2}}' '''.format(result))[1]
                scale_value = execute_cmd('''echo "{}" | awk '/Scale:/ {{print $2}}' '''.format(result))[1]
                add_value = execute_cmd('''echo "{}" | awk '/Add:/ {{print $2}}' '''.format(result))[1]
                triad_value = execute_cmd('''echo "{}" | awk '/Triad:/ {{print $2}}' '''.format(result))[1]
                copy_value_list.append(copy_value)
                scale_value_list.append(scale_value)
                add_value_list.append(add_value)
                triad_value_list.append(triad_value)
            result_map[node_bind]["Copy"] = copy_value_list
            result_map[node_bind]["Scale"] = scale_value_list
            result_map[node_bind]["Add"] = add_value_list
            result_map[node_bind]["Triad"] = triad_value_list
        os.chdir(CUR_PATH)
        title_name = "nodes"
        for mem_bind in mem_bind_list:
            title_name += "\t\t" + "Node" + mem_bind
        for j in self.test_list:
            execute_cmd('''echo "{}" > {}/{}_node_membind.log '''.format(title_name, log_path, j.lower()))
            for key, value in result_map.items():
                line_name = key
                for k in value[j]:
                    line_name += "\t\t" + k
                execute_cmd('''echo "{}" >> {}/{}_node_membind.log '''.format(line_name, log_path, j.lower()))

    def launch_socket_membind_test(self):
        """
        socket membind test
        :return:
        """
        os.chdir(LIB_PATH)
        log_path = os.path.join(LOG_PATH, "socket_membind")
        os.makedirs(log_path)
        result_map = {}
        node_bind_list = get_node_bind()
        mem_bind_list = get_mem_bind()
        socket = execute_cmd('''lscpu | awk '/Socket/ {print $NF}' ''')[1]
        if socket == "2":
            node_bind_list_temp = []
            node_bind_list_temp.append(",".join(node_bind_list[:len(node_bind_list) // 2]))
            node_bind_list_temp.append(",".join(node_bind_list[len(node_bind_list) // 2:]))
            mem_bind_list_temp = []
            mem_bind_list_temp.append(",".join(mem_bind_list[:len(mem_bind_list) // 2]))
            mem_bind_list_temp.append(",".join(mem_bind_list[len(mem_bind_list) // 2:]))
            node_bind_list = node_bind_list_temp
            mem_bind_list = mem_bind_list_temp
        elif socket == "4":
            node_bind_list_temp = []
            for i in range(0, len(node_bind_list), 4):
                node_bind_list_temp.append(",".join(node_bind_list[i:i+4]))
            node_bind_list = node_bind_list_temp
            mem_bind_list_temp = []
            for i in range(0, len(mem_bind_list), 4):
                mem_bind_list_temp.append(",".join(mem_bind_list[i:i+4]))
            mem_bind_list = mem_bind_list_temp
        else:
            node_bind_list = ",".join(node_bind_list)
            mem_bind_list = ",".join(mem_bind_list)
        for node_bind in node_bind_list:
            result_map[node_bind] = {}
            copy_value_list = []
            scale_value_list = []
            add_value_list = []
            triad_value_list = []
            for mem_bind in mem_bind_list:
                command = "numactl -N {} -m {} ./stream.8 ".format(node_bind, mem_bind)
                show_info_messages(command)
                result = execute_cmd(command)[1]
                execute_cmd('''echo "{}" >> {}/socket_membind.log'''.format(command, log_path))
                execute_cmd('''echo "{}" | sed 's/^/\t/' >> {}/socket_membind.log'''.format(result, log_path))
                copy_value = execute_cmd('''echo "{}" | awk '/Copy:/ {{print $2}}' '''.format(result))[1]
                scale_value = execute_cmd('''echo "{}" | awk '/Scale:/ {{print $2}}' '''.format(result))[1]
                add_value = execute_cmd('''echo "{}" | awk '/Add:/ {{print $2}}' '''.format(result))[1]
                triad_value = execute_cmd('''echo "{}" | awk '/Triad:/ {{print $2}}' '''.format(result))[1]
                copy_value_list.append(copy_value)
                scale_value_list.append(scale_value)
                add_value_list.append(add_value)
                triad_value_list.append(triad_value)
            result_map[node_bind]["Copy"] = copy_value_list
            result_map[node_bind]["Scale"] = scale_value_list
            result_map[node_bind]["Add"] = add_value_list
            result_map[node_bind]["Triad"] = triad_value_list
        os.chdir(CUR_PATH)
        title = "nodes"
        title_name = f"{title:12}"
        for mem_bind in mem_bind_list:
            mem = f"Node{mem_bind}"
            title_name += f"{mem:20}"
        for j in self.test_list:
            execute_cmd('''echo "{}" > {}/{}_socket_membind.log '''.format(title_name, log_path, j.lower()))
            for key, value in result_map.items():
                line_name = f"{key:12}"
                for k in value[j]:
                    line_name += f"{k:20}"
                execute_cmd('''echo "{}" >> {}/{}_socket_membind.log '''.format(line_name, log_path, j.lower()))

    
    def launch_bind_test(self):
        test_tool = "stream.8"
        log_path = os.path.join(LOG_PATH, "bind")
        os.makedirs(log_path)
        show_info_messages("start bind stream test")
        more_1_dpc = False
        total_memory_num = get_total_memory_num()
        present_memory_num = get_present_memory_num()
        if present_memory_num > (total_memory_num / 2):
            more_1_dpc = True
        if more_1_dpc:
            run_num = int(total_memory_num / 2)
            run_core = get_omp_affinity(run_num)
        else:
            run_num = int(present_memory_num)
            run_core = get_omp_affinity()
        command = f'''export OMP_NUM_THREADS="{run_num}";'''
        command += f'''export O64_OMP_AFFINITY_MAP="{run_core}";'''
        command += f'''./{test_tool}'''
        os.chdir(LIB_PATH)
        print(command)
        run_command(f'''{command} | tee -a {log_path}/run.log''')
        os.chdir(CUR_PATH)
        exist_flag = execute_cmd('''cat {}/run.log | grep "Copy" '''.format(log_path))[1]
        if exist_flag:
            memory_frequency = execute_cmd('''dmidecode -t memory | grep -iE "Configured ''' \
                                           '''Memory Speed:|Configured Clock Speed:" | grep ''' \
                                           '''-v "Unknown" | uniq | awk '{print $4}' ''')[1]
            memory_number = run_num 
            theoretical_value = int(memory_frequency) * int(memory_number) * 8
            measured_value = execute_cmd(f'''cat {log_path}/run.log | awk '/Add/ {{print $2}}' ''')[1]
            run_command(
                '''echo "Theoretical Value={}" | tee -a {}/run.log'''.format(theoretical_value,
                                                                                             log_path))
            run_command(
                '''echo "Measured Value={}" | tee -a {}/run.log'''.format(measured_value, log_path))
            efficiency = round(float(measured_value) / float(theoretical_value), 2)
            run_command(
                '''echo "Efficiency={}%" | tee -a {}/run.log'''.format(efficiency * 100, log_path))
            if efficiency >= 0.6:
                run_command('''echo -e "{} PASS {}" | tee -a {}/run.log'''.format(GREEN, END_COLOR, log_path))
            else:
                run_command('''echo -e "{} FAIL {}" | tee -a {}/run.log'''.format(RED, END_COLOR, log_path))

    def prepare_stream(self):
        """prepare stream.8
        """
        free_mem = execute_cmd('''free -g | awk '/Mem/ {print $4}' ''')[1]
        stream_array_size = float(free_mem) * 0.8 * 1024 * 1024 * 1024 / (8 *4)
        os.chdir(LIB_PATH)
        run_command('''gcc -O stream.c -fopenmp -mcmodel=large ''' \
                    f'''-DSTREAM_ARRAY_SIZE={stream_array_size} -DNTIMES=10 -o stream.8 ''')
        os.chdir(CUR_PATH)

    def run(self):
        """
        run test
        :return:
        """
        execute_cmd('''tar -xf {}/open64.tar.gz -C /usr/local/ '''.format(LIB_PATH))
        execute_cmd('''mkdir -p {}'''.format(LOG_PATH))
        # self.prepare_stream()
        if self.core_membind:
            self.launch_core_membind_test()
        if self.node_membind:
            self.launch_node_membind_test()
        if self.socket_membind:
            self.launch_socket_membind_test()
        if self.single:
            self.launch_single_test()
        if self.multi:
            self.launch_multi_test()
        if self.bind_mode:
            self.launch_bind_test()
        if (not self.core_membind) and \
            (not self.node_membind) and \
                (not self.socket_membind) and \
                    (not self.single) and (not self.multi) \
                        and (not self.bind_mode):
            self.launch_single_test()
            self.launch_multi_test()
            self.launch_core_membind_test()
            self.launch_node_membind_test()
            self.launch_socket_membind_test()


if __name__ == '__main__':
    run_hygon_stream = RunHygonStream()
    run_hygon_stream.run()
