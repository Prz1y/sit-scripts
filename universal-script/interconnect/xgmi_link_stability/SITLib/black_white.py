#!/usr/bin/python3
# -*- coding: utf-8 -*-
# @Time : 2023/1/5 14:29
# @Author : Deming Lee
import os
import subprocess
import csv
import re
import json
import sys
CUR_PATH = os.path.dirname(os.path.realpath(sys.argv[0]))+"/SITLib"
UPPER_PATH = os.path.abspath(os.path.join(CUR_PATH, "..",".."))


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


def check_messages():
    """
    检查黑白名单日志
    :return:
    """

    log_path = os.path.join(UPPER_PATH, "log","TestErrorLog", "SystemErrorLog")
   
    execute_cmd('''rm -rf {}/*'''.format(log_path))
    execute_cmd('''mkdir -p {}'''.format(log_path))
    white_error_list = []
    error_list = []
    if os.path.isfile("/var/log/messages"):
        log_cmd = "cat /var/log/messages"
    elif os.path.isfile("/var/log/syslog"):
        log_cmd = "cat /var/log/syslog"
    else:
        log_cmd = "journalctl --no-pager -o short-traditional"
    message_list = execute_cmd(log_cmd + ''' | awk '{$1=""; $2="";$3="";print $0}' | ''' \
                               '''sed 's/\\[[0-9.]*\\]//g' |  sed 's/^[[:space:]]*//g' | sort | uniq''')[1].split("\n")
    # message_list = execute_cmd('''cat ./messages.log | awk '{{$1=""; $2="";$3="";print $0}}' | ''' \
    #                            '''sed 's/\[[0-9.]*\]//g' | sed 's/^[[:space:]]*//g' | sort | uniq''')[1].split("\n")
    # message_list = execute_cmd('''cat ./messages.log | awk '{{$1=""; $2="";$3="";print $0}}' | ''' \
    #                            '''sed 's/[0-9]//g' | sed 's/^[[:space:]]*//g' | sort | uniq''')[1].split("\n")
    with open("keys.json", "r", encoding='utf-8') as file:
        keys = file.read()
    if keys:
        keys = json.loads(keys)
        black_keys = keys["black_list"][0]["black_keys"]
        white_keys = keys["black_list"][0]["white_keys"]
        black_keys_list = []
        white_keys_list = []
        for item in black_keys:
            black_keys_list.append(re.sub('\W+', '.', item))
        for item in white_keys:
            white_keys_list.append(re.sub('\W+', '.', item))
        for index, message_item in enumerate(message_list):
            for item in white_keys_list:
                ret = re.search(r'\b' + item + r'\b', message_item, re.I)
                # ret = re.search(item, message_item, re.I)
                ret1 = re.search("fail", message_item, re.I)
                ret2 = re.search("error", message_item, re.I)
                if ret1 or ret2:
                    continue
                if ret:
                    message_list[index] = "#####"
                    white_error_list.append(message_item)
        message_list = [i for i in message_list if i != "#####"]
        for index, message_item in enumerate(message_list):
            for item in black_keys_list:
                ret = re.search(r'\b' + item + r'\b', message_item, re.I)
                # ret = re.search(item, message_item, re.I)
                if ret:
                    error_list.append(message_item)
                    break
        black_err_list = []
        white_err_list = []
        black_exp_list = []
        white_exp_list = []
        other_err_list = []
        black_white_err_list = []
        with open("White-Black_List.csv") as fp:
            next(fp)
            fp_csv = csv.reader(fp)
            for row in fp_csv:
                if row[7].strip() == "N/A" or row[7].strip() == "NA":
                    if row[8] and (row[8] not in black_err_list):
                        black_err_list.append(row[8])
                        black_exp_list.append(row[9])
                else:
                    if row[7] and (row[7] not in white_err_list):
                        white_err_list.append(row[7])
                        white_exp_list.append(row[9])
        white_err_file = open(os.path.join(log_path, "white.log"), "a")
        for white_err_line, white_exp_line in zip(white_err_list, white_exp_list):
            white_err_count = 0
            key_words = [i.strip() for i in white_err_line.split(" ") if i.strip()]
            flag_exit = 0
            flag_count = 0
            for error_item_index, error_item in enumerate(error_list):
                for key_item in key_words:
                    if error_item.find(str(key_item)) == -1:
                        flag_exit = 1
                        break
                    else:
                        flag_exit = 2
                if flag_exit == 2:
                    flag_count = 1
                    if white_err_count == 0:
                        white_err_count = 1
                        white_err_file.write("=============================================================\n")
                        white_err_file.write("报错日志:\n")
                        white_err_file.write(str(error_item) + "\n")
                        error_list[error_item_index] = "#####"
                        black_white_err_list.append(str(error_item))
                    else:
                        white_err_count += 1
                        black_white_err_list.append(str(error_item))
            if flag_count == 1:
                # white_err_file.write("错误出现的次数：" + str(white_err_count) + "\n")
                white_err_file.write("日志解释:\n")
                white_exp_line_list = white_exp_line.split("\n")
                for white_exp_line_item in white_exp_line_list:
                    white_err_file.write(white_exp_line_item + "\n")
                white_err_file.write("\n")

        for item in white_error_list:
            white_err_file.write("=============================================================\n")
            white_err_file.write("报错日志:\n")
            white_err_file.write(str(item) + "\n")
            white_err_file.write("日志解释:\n")
            white_err_file.write("空（请及时添加至黑白名单）\n")

        error_list = [i for i in error_list if i != "#####"]

        black_err_file = open(os.path.join(log_path, "black.log"), "a")
        for black_err_line, black_exp_line in zip(black_err_list, black_exp_list):
            black_err_count = 0
            key_words = [i.strip() for i in black_err_line.split(" ") if i.strip()]
            flag_exit = 0
            flag_count = 0
            for error_item_index, error_item in enumerate(error_list):
                for key_item in key_words:
                    if error_item.find(str(key_item)) == -1:
                        flag_exit = 1
                        break
                    else:
                        flag_exit = 2
                if flag_exit == 2:
                    flag_count = 1
                    if black_err_count == 0:
                        black_err_count = 1
                        black_err_file.write("=============================================================\n")
                        black_err_file.write("报错日志:\n")
                        black_err_file.write(str(error_item) + "\n")
                        error_list[error_item_index] = "#####"
                        black_white_err_list.append(str(error_item))
                    else:
                        black_err_count += 1
                        black_white_err_list.append(str(error_item))
            if flag_count == 1:
                # black_err_file.write("错误出现的次数：" + str(black_err_count) + "\n")
                black_err_file.write("日志解释:\n")
                black_exp_line_list = black_exp_line.split("\n")
                for black_exp_line_item in black_exp_line_list:
                    black_err_file.write(black_exp_line_item + "\n")
                black_err_file.write("\n")

        error_list = [i for i in error_list if i != "#####"]
        other_err_file = open(os.path.join(log_path, "black.log"), "a")
        for error_item in error_list:
            if error_item in black_white_err_list:
                continue
            else:
                # error_item = re.sub("/\\[\d*|[1-9]\d*\.\d*|0\.\d*[1-9]|[1-9]\d*\\]/g", '', error_item)
                error_item = execute_cmd('''echo "{}" | sed 's/\[[0-9.]*\]//g' '''.format(error_item))[1]
                other_err_list.append(error_item)
        other_err_set = set(other_err_list)
        for other_err_set_item in other_err_set:
            other_err_file.write("=============================================================\n")
            other_err_file.write("报错日志：\n")
            other_err_file.write(str(other_err_set_item) + "\n")
            # other_err_file.write("错误出现的次数：" + str(other_err_list.count(str(other_err_set_item))) + "\n")
            other_err_file.write("日志解释:\n")
            other_err_file.write("空（请及时添加至黑白名单）\n")
            other_err_file.write("\n")

        white_err_file.close()
        black_err_file.close()
        other_err_file.close()


if __name__ == '__main__':
    check_messages()
