#!/usr/bin/python3
# -*- coding: utf-8 -*-
'''
@File    :   Logger.py
@Time    :   2024/10/09 19:42:21
@Author  :   linyp 
@Version :   1.0
@Desc    :   None
'''


import logging
import os
import datetime
import sys

def add_upper_levels_to_sys_path(levels):
    current_path = os.path.dirname(os.path.realpath(__file__))
    for _ in range(levels):
        current_path = os.path.abspath(os.path.join(current_path, ".."))
        sys.path.append(current_path)
add_upper_levels_to_sys_path(1) # 调用函数来添加多个上层路径到sys.path

CURRENT_TIME = datetime.datetime.now().strftime("%Y-%m-%d-%H-%M-%S")
CUR_PATH = os.path.split(os.path.realpath(__file__))[0]
UPPER_PATH = os.path.abspath(os.path.join(CUR_PATH, ".."))



def singleton(cls):
    instances = {}

    def get_instance(*args, **kwargs):
        if cls not in instances:
            instances[cls] = cls(*args, **kwargs)
        return instances[cls]

    return get_instance


@singleton
class MyTxtLogger(logging.Logger):
    """日志文本类

    Args:
        logging (_type_): _description_
    """

    def __init__(self, log_path, name=None, level=logging.DEBUG):
        super().__init__(name, level)
        # self.log_path = os.path.join(UPPER_PATH, "TestLog", CURRENT_TIME)
        self.log_path = log_path
        if not os.path.isdir(self.log_path):
            os.makedirs(self.log_path)
        file = os.path.join(self.log_path, "Execute_Test.txt")
        fmt = "%(asctime)s %(levelname)s %(filename)s(line:%(lineno)d): %(message)s"
        formatter = logging.Formatter(fmt)
        console_handler = logging.StreamHandler()
        console_handler.setFormatter(formatter)
        file_handler = logging.FileHandler(filename=file, encoding="utf-8")
        file_handler.setFormatter(formatter)
        self.addHandler(console_handler)
        self.addHandler(file_handler)
