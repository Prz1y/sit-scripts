
import os
import configparser
import datetime
import time
import subprocess
import json
import sys
from SITLib.Parameter import *


def get_config(*args):
    """从上层目录中的config.ini文件中获取信息

    Returns:
        dict or str: 根据参数个数返回不同的类型
        当为一个参数时，返回查找的[**]下面的dict
        当为两个参数时，返回字符串
    """
    try:
        config = configparser.RawConfigParser()
        config.optionxform = str
        config_file = os.path.join(UPPER_PATH, "config.ini")
        config.read(config_file, encoding='utf-8')
        if len(args) == 1:
            config_dict = {}
            for key, value in config[args[0]].items():
                config_dict[key] = value
            return config_dict
        elif len(args) == 2:
            return config.get(args[0], args[1])
    except:
        print("参数不存在，请检查")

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


def get_split_by_LF(text):
    return [i.strip() for i in text.split('\n') if i.strip()]
    





