
import os
import sys
import threading
import time
import sys


def add_upper_levels_to_sys_path(levels):
    current_path = os.path.dirname(os.path.realpath(__file__))
    for _ in range(levels):
        current_path = os.path.abspath(os.path.join(current_path, ".."))
        sys.path.append(current_path)
add_upper_levels_to_sys_path(1) # 调用函数来添加多个上层路径到sys.path

from SITLib.utils import execute_cmd, get_split_by_LF, get_config
from SITLib.Commcheck import get_system_hdd, get_all_nvme, get_disk_smart, collect_black_log, get_now_time, iostat_record, power_off_nvme, power_on_nvme, is_fio_installed, is_iostat_installed, get_hdd_bdf, get_hdd_speed, collect_log, clear_log
from SITLib.Messages import write_log, print_colored
from SITLib.Parameter import *

from SITLib.Mylogger import MyTxtLogger

logger = MyTxtLogger(sys.argv[1])
loop=int(get_config("Nvme_Power_on_off_Stress","loop"))
stress_list = [i for i in range(1, loop+1)]
info_log = os.path.join(logger.log_path, "Nvme_Power_on_off_Stress", "info_log")
iostat_log = os.path.join(logger.log_path, "Nvme_Power_on_off_Stress", "iostat_log")
error_log = os.path.join(logger.log_path, "Nvme_Power_on_off_Stress", "error.log")
system_log = os.path.join(logger.log_path, "Nvme_Power_on_off_Stress", "system_log")
fio_log = os.path.join(logger.log_path, "Nvme_Power_on_off_Stress", "fio_log")
for log_path in [info_log, iostat_log, system_log, fio_log]:
    if not os.path.exists(log_path):
        os.makedirs(log_path)



class FWSTRESS():

    def __init__(self):
        # self.check_for_require()
        self.system_hdd = get_system_hdd()
        self.list_all_hdd = get_all_nvme()
        self.error_list = []
        # self.check_fields = "Critical warning/Composite Temperature/Available Spare/Available Spare Threshold/Percentage Used/Data Units Read/Data Units Written/Host Read Commands/Host Write Commands/Controller Busy Time/Power Cycles/ Power on hours/Unsafe shutdowns/Media and Data Integrity Errors/Number of Error Information Log Entries"
        # self.check_fields_list = self.check_fields.split("/")
        if self.system_hdd in self.list_all_hdd:
            self.list_all_hdd.remove(self.system_hdd)
    
    def check_for_require(self):
        if not is_fio_installed():
            print_colored("please install fio",RED)
            sys.exit(1)
        if not is_iostat_installed():
            print_colored("please install iostat",RED)
            sys.exit(1)
    
    def pre_check(self,loop,flag=0):
        log_path = os.path.join(info_log,f"{loop}_detail.log")
        if flag == 0:
            title = f"==========={loop} loop Initial information collection START==========="
        else:
            title = f"==========={loop} loop end information collection START==========="
        write_log(title,log_path)
        #check nvme number
        write_log("Nvme hard drive on the machine:",log_path)
        ret = execute_cmd(''' nvme list ''')[1]
        write_log(ret,log_path)
        correct_num = get_config("Nvme_Power_on_off_Stress","nvme_num")
        correct_num = int(correct_num)
        msg = "check nvme number"
        if correct_num == len(get_all_nvme()):
            print_colored(msg, GREEN)
            logger.info(f"{msg} ... PASS")
        else:
            print_colored(msg, RED)
            logger.info(f"{msg} ... FAIL")
            if flag == 0:
                msg = f"At the beginning of the {loop} loop ,disk number is: {len(get_all_nvme())}, expected to be {correct_num} ... FAIL"
            else:
                msg = f"At the end of the {loop} loop, disk number is {len(get_all_nvme())}, expected to be {correct_num} ... FAIL"
            self.error_list.append(f"{msg}")
        #check bmc sel
        write_log("BMC SEL log:",log_path)
        ret = execute_cmd(''' ipmitool sel elist ''')[1]
        write_log(ret,log_path)
        cmd = ''' ipmitool sel elist|grep -iE "error|fail" '''
        ret = execute_cmd(cmd)[1]
        msg = "check bmc sel"
        if (not ret) or (ret == "SEL has no entries"):
            print_colored(msg, GREEN)
            logger.info(f"{msg} ... PASS")
        else:
            print_colored(msg, RED)
            logger.info(f"{msg} ... FAIL")
            if flag == 0:
                msg = f"At the beginning of the {loop} loop, BMC SEL found error" + "\n" + ret
            else:
                msg = f"At the end of the {loop} loop, BMC SEL found error" + "\n" + ret
            self.error_list.append(f"{msg} ... FAIL")
        #smart
        write_log("Hard disk smart information:",log_path)
        self.pre_record(log_path)
        #check link speed
        write_log("Negotiation rate of nvme hard drive on the machine:",log_path)
        for hdd in self.list_all_hdd:
            ret_list = get_hdd_speed(hdd, log_path)
            msg = f"{hdd} check speed"
            for ret in ret_list:
                if ("16GT/s" in ret) and ("x4" in ret):
                    print_colored(msg, GREEN)
                    logger.info(f"{msg} ... PASS")
                else:
                    print_colored(msg, RED)
                    logger.info(f"{msg} ... FAIL")
                    if flag == 0:
                        msg = f"At the beginning of the {loop} loop, expected to be Speed 16GT/s, Width x4, actually " + "\n" + ret
                    else:
                        msg = f"At the end of the {loop} loop, expected to be Speed 16GT/s, Width x4, actually " + "\n" + ret
                    self.error_list.append(f"{msg} ... FAIL")

        if flag == 0:
            title = f"==========={loop} loop Initial information collection END==========="
        else:
            title = f"==========={loop} loop end information collection END==========="
        write_log(title,log_path)

    
    def pre_record(self, log_path):
        for hdd in self.list_all_hdd:
            get_disk_smart(hdd, log_path)

    def run(self):
        
        clear_log()
        for value in stress_list:
            self.error_list = []
            print_colored(f'''====================START {value} TEST=============================''',YELLOW)
            logger.info(f'''====================START {value} TEST=============================''')
            self.pre_check(value)
            smart_log_path = os.path.join(logger.log_path, "Nvme_Power_on_off_Stress","initial_smart.log")
            job_list = []
            for hdd in self.list_all_hdd:
                tmp = hdd.split("/")[-1]
                cmd = f''' fio --name=Stress_{tmp} --rw=rw --rwmixread=70 --direct=1 --ioengine=libaio --numjobs=1 --filename={hdd} --bs=1024k --iodepth=32 --runtime=60 --time_based --group_reporting >> {fio_log}/{value}_{tmp}.log'''
                p = threading.Thread(target=execute_cmd, args=(cmd,))
                job_list.append(p)
            iostat_log_path = os.path.join(iostat_log, f"{value}_iostat.log")
            p_iostat = threading.Thread(target=iostat_record, args=(iostat_log_path,))
            p_iostat.start()
            for p in job_list:
                p.start()
            for hdd in self.list_all_hdd:
                msg = f"power off {hdd}"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                #power off
                slotID = power_off_nvme(hdd)
                time.sleep(10)
                #check nvme
                cmd = f''' ls {hdd}'''
                code = execute_cmd(cmd)[0]
                msg = f"Verify {hdd} cannot be recognized"
                if code != 0:
                    print_colored(msg, GREEN)
                    logger.info(f"{msg} ... PASS")
                else:
                    print_colored(msg, RED)
                    logger.info(f"{msg} ... FAIL")
                    self.error_list.append(f"{msg} ... FAIL")
                #power on
                msg = f"power on {hdd}"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                power_on_nvme(hdd, slotID)
            for p in job_list:
                p.join()
            execute_cmd(''' pkill -f iostat''')
            p_iostat.join()
            time.sleep(10)
            self.pre_check(value,1)
            print_colored(f'''====================END {value} TEST=============================''',YELLOW)
            logger.info(f'''====================END {value} TEST=============================''')
            if self.error_list:
                msg = f"error loop:loop{value}"
                write_log(msg,error_log)
                write_log(self.error_list,error_log)
                print_colored(f"there are some errors in {value} loop,pls see {error_log} for detail", RED)
        collect_log(system_log)
            
            
        
if __name__ == '__main__':
    run_test = FWSTRESS()
    run_test.run()