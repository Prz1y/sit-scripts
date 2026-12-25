#!/usr/bin/python3
# -*- coding: utf-8 -*-
'''
@File    :   run.py
@Time    :   2024/10/09 19:24:14
@Author  :   linyp 
@Version :   1.0
@Desc    :   None
'''
import sys
import os
import datetime
from SITLib.utils import execute_cmd, get_config
from SITLib.Parameter import *
from SITLib.Messages import print_colored, banner
from SITLib.Mylogger import MyTxtLogger
from SITLib.Commcheck import is_fio_installed, is_iostat_installed, is_ipmitool_installed, is_umtool_installed

CURRENT_TIME = datetime.datetime.now().strftime("%Y-%m-%d-%H-%M-%S")
log_path = os.path.join(UPPER_PATH, "TestLog", CURRENT_TIME)
logger = MyTxtLogger(log_path)

class RunTest:
    """main class for test
    """

    def __init__(self) -> None:
        self.case_list = []
        self.test_case_path = os.path.join(UPPER_PATH, "TestList")

    def load_case(self):
        """加载用例到测试列表中
        """
        test_list = "TestList"
        for key, value in get_config(test_list).items():
            path = self.test_case_path
            for item_path in key.split("."):
                path = os.path.join(path, item_path)
            test_case = os.path.join(self.test_case_path, path + ".py")
            if value == "1" and os.path.isfile(test_case):
                self.case_list.append(test_case)
    
    def pre_check(self):
        os.chdir(TOOL_PATH)
        return_code = execute_cmd(''' nvme --help ''')[0]
        if return_code != 0:
            nvme_tool = os.path.join(TOOL_PATH, "nvme-cli-master.zip")
            execute_cmd(f''' unzip {nvme_tool} ''')
            os.chdir(os.path.join(TOOL_PATH,"nvme-cli-master"))
            execute_cmd(''' make;make all;make install''')
            os.chdir(TOOL_PATH)
            execute_cmd(''' rpm -ivh nvme-cli-1.8.1-3.el7.x86_64.rpm ''')
            code = execute_cmd(''' nvme --help ''')[0]
            if return_code != 0:
                print_colored("please install nvme manually!")
                sys.exit(1)
        if not is_fio_installed():
            print_colored("please install fio",RED)
            sys.exit(1)
        if not is_iostat_installed():
            print_colored("please install iostat",RED)
            sys.exit(1)
        
        if not is_ipmitool_installed():
            print_colored("please install impitool",RED)
            sys.exit(1)
        
        if not is_umtool_installed():
            umtool_path = os.path.join(TOOL_PATH, "umtool-1.0.2.1-2.x86_64.rpm")
            execute_cmd(f''' rpm -ivh {umtool_path}''')
            if not is_umtool_installed():
                print_colored("please install umtool",RED)
                sys.exit(1)

    def run(self):
        """开始测试
        """
        self.pre_check()
        self.load_case()

        print(self.case_list)
        for test_item in self.case_list:
            try:
                banner(f"START TEST: {test_item}")
                logger.info(f"START TEST: {test_item}")
                os.system(f''' python3 {test_item} {logger.log_path}''')
            except Exception as e:
                print_colored(e, RED)
                logger.error(e)
            finally:
                banner(f"END TEST: {test_item}")
                logger.info(f"END TEST: {test_item}")
     
if __name__ == '__main__':
    run_test = RunTest()
    run_test.run()