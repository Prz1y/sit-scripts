
import os
import sys

def add_upper_levels_to_sys_path(levels):
    current_path = os.path.dirname(os.path.realpath(__file__))
    for _ in range(levels):
        current_path = os.path.abspath(os.path.join(current_path, ".."))
        sys.path.append(current_path)
add_upper_levels_to_sys_path(1) # 调用函数来添加多个上层路径到sys.path

from SITLib.utils import execute_cmd, get_split_by_LF, get_config
from SITLib.Commcheck import get_system_hdd, get_all_nvme, get_disk_smart, collect_black_log, get_now_time, iostat_record, power_off_nvme, power_on_nvme, collect_log, clear_log, remove_nvme_right
from SITLib.Parameter import *
from SITLib.Messages import write_log, print_colored

from SITLib.Mylogger import MyTxtLogger

logger = MyTxtLogger(sys.argv[1])
disk_log = os.path.join(logger.log_path, "Nvme_Open_Source_Tool_Test", "disk_log")
system_log = os.path.join(logger.log_path, "Nvme_Open_Source_Tool_Test", "system_log")
for log_path in [disk_log, system_log ]:
    if not os.path.exists(log_path):
        os.makedirs(log_path)



class FWSTRESS():

    def __init__(self):
        self.system_hdd = get_system_hdd()
        self.list_all_hdd = get_all_nvme()
        self.error_list = []
        # self.check_fields = "Critical warning/Composite Temperature/Available Spare/Available Spare Threshold/Percentage Used/Data Units Read/Data Units Written/Host Read Commands/Host Write Commands/Controller Busy Time/Power Cycles/ Power on hours/Unsafe shutdowns/Media and Data Integrity Errors/Number of Error Information Log Entries"
        # self.check_fields_list = self.check_fields.split("/")
        # if self.system_hdd in self.list_all_hdd:
        #     self.list_all_hdd.remove(self.system_hdd)

    def run(self):
        clear_log()
        nvme_test_dict = get_config("Nvme_Open_Source_Tool_Test")
        for hdd in self.list_all_hdd:
            nvme_list = [] 
            for key,value in nvme_test_dict.items():
                if value == "1":
                    cmd = " ".join(key.split("_"))
                    if ("format" in cmd) and (hdd.strip() == self.system_hdd.strip()):
                        continue
                    elif ("format" in cmd) and (hdd.strip() != self.system_hdd.strip()):
                        tmp = f"{cmd} {hdd} -s 0"
                        nvme_list.append(tmp)
                        tmp = f"{cmd} {hdd} -s 1"
                        nvme_list.append(tmp)
                        tmp = f"{cmd} {hdd} -n 1 -s 0"
                        nvme_list.append(tmp)
                        tmp = f"{cmd} {hdd} -n 1 -s 1"
                        nvme_list.append(tmp)
                    elif ("reset" in cmd) and (hdd.strip() == self.system_hdd.strip()):
                        continue
                    elif ("reset" in cmd) and (hdd.strip() != self.system_hdd.strip()):
                        tmp = remove_nvme_right(hdd)
                        cmd = f"{cmd} {tmp}"
                        nvme_list.append(cmd)
                    else:
                        cmd = f"{cmd} {hdd}"
                        nvme_list.append(cmd)
            # print(1111111)
            # print(nvme_list)
            # print(1111111)
            for cmd in nvme_list:
                hdd = hdd.split("/")[-1]
                log_path = os.path.join(disk_log, f"{hdd}.log")
                code,ret = execute_cmd(cmd)
                if code == 0:
                    print_colored(cmd, GREEN)
                    logger.info(f"{cmd} ... PASS")
                else:
                    print_colored(cmd, RED)
                    logger.info(f"{cmd} ... FAIL")
                    self.error_list.append(f"{cmd} ... FAIL")
                msg = f'''================nvme log query and collect:{cmd}================'''
                write_log(msg, log_path)
                write_log(ret, log_path)
                write_log("\n", log_path)

        if self.error_list:
            error_log = os.path.join(logger.log_path, "Nvme_Open_Source_Tool_Test", "error.log")
            write_log(self.error_list,error_log)
            print_colored(f"there are some errors,pls see {error_log} for detail", RED)
        collect_log(system_log)
        
            

if __name__ == '__main__':
    run_test = FWSTRESS()
    run_test.run()