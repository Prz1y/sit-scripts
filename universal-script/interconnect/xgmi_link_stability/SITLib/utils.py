#!/usr/bin/python3
# -*- coding: utf-8 -*-
# @Time : 2024/7/8
# @Author : sunyc1
import os
import subprocess
import time
import configparser
import sys
import re
import datetime

SVN_IP = os.environ.get("SIT_SVN_IP", "svn.example.internal")
CUR_PATH = os.path.dirname(os.path.realpath(sys.argv[0]))+"/SITLib"
UPPER_PATH = os.path.abspath(os.path.join(CUR_PATH, ".."))
LIB_PATH = os.path.join(UPPER_PATH, "SITLib")
STRESS_PATH = os.path.join(UPPER_PATH, "Stress")


def show_debug_messages(messages):
    """
    打印debug信息
    :param messages:
    :return:
    """
    print("current time: {}  {} ".format(time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def show_info_messages(messages):
    """
    打印正常信息
    :param messages:
    :return:
    """
    print("current time: {} \033[0;32m {} \033[0m".format(
        time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def show_warn_messages(messages):
    """
    打印警告信息
    :param messages:
    :return:
    """
    print("current time: {} \033[0;33m {} \033[0m".format(
        time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def show_fail_messages(messages):
    """
    打印错误信息
    :param messages:
    """
    print("current time: {} \033[0;31m {} \033[0m".format(
        time.strftime('%Y-%m-%d %H:%M:%S'), messages))


def execute_cmd(cmd):
    """
    执行命令行
    :param cmd:
    :return:
    """
    try:
        code, value = subprocess.getstatusoutput(cmd)
    except Exception as e:
        code = 1
        value = ""
    return code, value


def write_logs(filename, messages):
    """
    将日志写入指定文件
    :param filename:
    :param messages:
    :return:
    """
    with open(filename, mode="a", encoding="utf-8") as fp:
        fp.write("{}\n".format(messages))


def run_command(command):
    """
    通过os.system运行指令
    :param command:
    :return:
    """
    os.system(command)


def install_svn():
    """
    安装svn
    :return:
    """
    return_code = execute_cmd('''svn -h''')[0]
    if return_code != 0:
        execute_cmd('''yum -y install svn''')
    return_code = execute_cmd('''svn -h''')[0]
    if return_code != 0:
        execute_cmd('''apt-get -y install subversion''')
    return_code = execute_cmd('''svn -h''')[0]
    if return_code != 0:
        show_fail_messages("failed to install svn")
        return False
    else:
        return True


def get_machine_check():
    """
    从SVN获取machine check
    :return:
    """
    os.chdir(UPPER_PATH)
    if os.path.isdir("MachineCheck"):
        show_info_messages("Machine check exits, program continues to run.")
    else:
        exit_flag = execute_cmd(
            '''ls | grep "Common-ALL-ALL-Server-HW-MachineCheck-V.*.tar.gz" ''')[1]
        if exit_flag:
            show_info_messages(
                "The current directory contains toolkits, so there is no need to download them from SVN"
            )
            directory_name = exit_flag.split(".tar.gz")[0]
            execute_cmd('''tar xf {}'''.format(exit_flag))
            execute_cmd('''mv {} ./MachineCheck'''.format(directory_name))
        else:
            show_info_messages("try to get machine check toolkits from svn")
            install_flag = install_svn()
            if install_flag:
                download_command = "svn export svn://{}/SIT/Hardware/MachineCheck/Common_MachineCheck " \
                                   "--no-auth-cache".format(SVN_IP)
                return_code = execute_cmd(download_command)[0]
            else:
                download_command = '''wget  -r  -np -nH -R index.html   http://svn.example.internal/SIT/Hardware/''' \
                                   '''MachineCheck/Common_MachineCheck/'''
                return_code = execute_cmd(download_command)[0]
                execute_cmd(
                    '''mv  SIT/Hardware/MachineCheck/Common_MachineCheck Common_MachineCheck'''
                )
                execute_cmd('''rm -rf SIT/''')
            if return_code == 0:
                os.chdir(os.path.join(UPPER_PATH, "Common_MachineCheck"))
                exit_flag = execute_cmd(
                    '''ls | grep "Common-ALL-ALL-Server-HW-MachineCheck-V1.*.tar.gz" '''
                )[1]
                directory_name = exit_flag.split(".tar.gz")[0]
                execute_cmd('''tar xf {}'''.format(exit_flag))
                execute_cmd('''mv {} ../MachineCheck'''.format(directory_name))
                os.chdir(UPPER_PATH)
                execute_cmd('''rm -rf Common_MachineCheck/ ''')
            else:
                show_fail_messages("failed to download machine check")
                show_fail_messages("pls download from svn://{}/SIT/Hardware/MachineCheck/"
                                   "Common_MachineCheck/".format(SVN_IP))
                show_fail_messages("put the toolkit in this directory, so exit")
                sys.exit(1)
    os.chdir(UPPER_PATH)


def do_machine_check(username=os.environ.get("BMC_USER", "admin"), password=os.environ.get("BMC_PASS", "")):
    """运行machine check

    Args:
        username (_type_): _description_
        password (_type_): _description_
    """
    os.chdir(os.path.join(UPPER_PATH, "MachineCheck"))
    MACHINE_CHECK_PATH = os.path.join(UPPER_PATH, "MachineCheck")
    run_command("sh MachineCheck.sh {} {}".format(username, password))
    execute_cmd('''sed -i '/SSSTC.*171/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/SSSTC.*172/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/SSSTC.*175/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/RSYE.*5/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/RSYE.*171/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/RSYE.*172/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/RSYE.*184/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    execute_cmd('''sed -i '/RSYE.*187/d' {}/Result/check.log'''.format(MACHINE_CHECK_PATH))
    os.chdir(UPPER_PATH)

def diff_machine_check(before_file, after_file, log_path):
    """
    对比前后machine check，检查不同
    :param before_file:
    :param after_file:
    :param log_path:
    :return:
    """
    diff_flag = execute_cmd('''diff {} {}'''.format(before_file, after_file))[1]
    if diff_flag:
        show_fail_messages("After test, the machine check is abnormal, see error_machine.log for detail.")
        execute_cmd('''echo "{}" >> {}/error_machine.log '''.format(diff_flag, log_path))

def count_time(current_loop,log_file):
    """计算stress时间


    Returns:
        _type_: _description_
    """
    show_info_messages("count loop stress time")
    cycle_time_file = log_file

    current_time = datetime.datetime.now().strftime("%Y-%m-%d_%H:%M:%S")
    if current_loop == 0:

        time_before = execute_cmd(
            "sed -n '$p' {} |awk {{'print $2,$3'}}".format(cycle_time_file))[1]
        execute_cmd('''sed -i '$d' {} '''.format(cycle_time_file))
        write_logs(
            cycle_time_file,
            "{0:<10}{1:<22}{2:<10}".format("0", time_before, "0"))

    else:
        time_before = execute_cmd(
            "sed -n '$p' {} |awk {{'print $2'}}".format(cycle_time_file))[1]
        time_before_datetime = datetime.datetime.strptime(time_before,
                                                          "%Y-%m-%d_%H:%M:%S")
        current_time_datetime = datetime.datetime.strptime(current_time,
                                                           "%Y-%m-%d_%H:%M:%S")
        time_count = (current_time_datetime - time_before_datetime).seconds
        execute_cmd('''sed -i '$d' {} '''.format(cycle_time_file))
        write_logs(
            cycle_time_file,
            "{0:<10}{1:<22}{2:<10}".format(current_loop, time_before,
                                                  time_count))
    return current_time


def countdown(down_time):
    """
    倒计时
    :param down_time:
    :return:
    """
    for i in range(down_time, 0, -1):
        print("\r{} ".format(i), end="", flush=True)
        time.sleep(1)
    print(" ")


def is_lmbench_installed():
    """检查lmbench是否安装

    Returns:
        _type_: _description_
    """
    file = os.path.join(LIB_PATH, "lmbench3", "bin", "x86_64-linux-gnu", "bw_mem")
    if os.path.isfile(file):
        return True
    else:
        return False

def is_numactl_installed():
    """
    检查numactl是否安装
    :return:
    """
    return_code = execute_cmd("numactl -s")[0]
    if return_code == 0:
        return True
    else:
        return False


def is_el9():
    """
    检测是否是redhat9
    :return:
    """
    REDHAT9 = execute_cmd('''cat /etc/redhat-release 2>/dev/null | grep 'Red Hat ''' \
                          '''Enterprise Linux release 9.0 ' |wc -l''')[1]
    if REDHAT9 == "1":
        return True
    else:
        return False


def is_debian():
    """
    检查是否是基于debian的系统
    :return:
    """
    return_code = execute_cmd("apt-get --help")[0]
    if return_code == 0:
        return True
    else:
        return False



def get_split_by_LF(text):
    return [i.strip() for i in text.split('\n') if i.strip()]


def get_system_hdd():
    """
    获取系统硬盘
    :return:
    """
    return_result = execute_cmd('''lsblk | grep '/boot' | sed -n '1p' ''')[1].split(
        " ")[0].strip()
    if return_result.find("sd") != -1:
        return re.findall("(sd.*)[0-9]", return_result)[0]
    elif return_result.find("nvme") != -1:
        return re.findall("(nvme.*n.).*", return_result)[0]


def get_all_hdd():
    """
    获取所有硬盘
    :return:
    """
    hdd = execute_cmd(
        '''iostat -x 1 1 | sed -n '7,$p' | awk {'print $1'} | grep -v '^dm' ''')[1]
    list_hdd = get_split_by_LF(hdd)
    return list_hdd


def get_node_bind():
    """
    获取node bind
    :return:
    """
    return execute_cmd('''numactl --show | awk '/nodebind:/ {split($0,arr,":");print arr[2]}' ''')[1].strip().split()


def get_mem_bind():
    """
    获取mem bind
    :return:
    """
    return execute_cmd('''numactl --show | awk '/membind:/ {split($0,arr,":");print arr[2]}' ''')[1].strip().split()



def get_hwmonitor():
    """
        从SVN上获取hwmonitor
        :return:
        """
    os.chdir(UPPER_PATH)
    if os.path.isdir("HwMonitor"):
        show_info_messages("HwMonitor exits, program continues to run.")
    else:
        exit_flag = execute_cmd('''ls | grep "Common-ALL-ALL-Server-HW-Stress_Monitor_Tool-V1.*.tar.gz" ''')[1]
        if exit_flag:
            show_info_messages("The current directory contains toolkits, so there is no need to download them from SVN")
            directory_name = exit_flag.split(".tar.gz")[0]
            execute_cmd('''tar xf {}'''.format(exit_flag))
            execute_cmd('''mv {} ./HwMonitor'''.format(directory_name))
        else:
            show_info_messages("try to get hw monitor toolkits from svn")
            install_svn()
            download_command = "svn export svn://{}/SIT/Hardware/Function/HWMonitor " \
                               "--no-auth-cache".format(SVN_IP)
            return_code = execute_cmd(download_command)[0]
            if return_code == 0:
                os.chdir(os.path.join(UPPER_PATH, "HWMonitor"))
                exit_flag = execute_cmd('''ls | grep "Common-ALL-ALL-Server-HW-Stress_Monitor_Tool-V1.*.tar.gz" ''')[1]
                directory_name = exit_flag.split(".tar.gz")[0]
                execute_cmd('''tar xf {}'''.format(exit_flag))
                execute_cmd('''mv {} ../HwMonitor'''.format(directory_name))
                os.chdir(UPPER_PATH)
                execute_cmd('''rm -rf HWMonitor/ ''')
            else:
                show_fail_messages("failed to download HwMonitor")
                show_fail_messages("pls download from svn://{}/SIT/Hardware/Function/HWMonitor/".format(SVN_IP))
                show_fail_messages("put the toolkit in this directory, so exit")
    os.chdir(UPPER_PATH)


def get_config(*args,filename=f"{UPPER_PATH}/config.ini"):
    """
        Build :
            2022/6/1 denglinfeng
        Function purpose:
            从ini中获取信息
        Args:
            可以带入1个或两个2个参数
            1个参数:(群组名),将以列表的形式返回整个群组
            2个参数:(群组名, key),将返回key对应的value
            3个参数:filename=读取文件名称
        Returns:
            list or str
        Raises:
            当输入参数在ini中不存在时, 会提示参数不存在
        changelist:
            2023/04/23 qianchy 读取文件名称修改为可设置
    """
    try:
        config = configparser.RawConfigParser()
        config.optionxform = str
        path = filename
        config.read(path, encoding="utf-8")
        if len(args) == 1:
            ConfDict = {}
            for key, value in config[args[0]].items():
                ConfDict[key] = value
            return ConfDict
        elif len(args) == 2:
            return config[args[0]][args[1]]
    except Exception as e:
        print("参数不存在,请检查%s: %s" % (str(args), e))
        return None

def get_test_section(section="Socket"):
    """
    获取config.ini中测试Section
    :return:
    """
    try:
        config = configparser.RawConfigParser()
        config.optionxform = str
        path = os.path.join(UPPER_PATH, "config.ini")
        config.read(path, encoding='utf-8')
        items = config.sections()
        items=[item for item in items if re.search(section,item,re.IGNORECASE)]

    except Exception as e:
        items = []
        print(e)
    return items