
import os
import sys
import threading

def add_upper_levels_to_sys_path(levels):
    current_path = os.path.dirname(os.path.realpath(__file__))
    for _ in range(levels):
        current_path = os.path.abspath(os.path.join(current_path, ".."))
        sys.path.append(current_path)
add_upper_levels_to_sys_path(1) # 调用函数来添加多个上层路径到sys.path

from SITLib.utils import execute_cmd, get_split_by_LF, get_config
from SITLib.Commcheck import get_system_hdd, get_all_nvme, get_disk_smart, collect_black_log, get_now_time, iostat_record, power_off_nvme, power_on_nvme, collect_log, clear_log
from SITLib.Parameter import *
from SITLib.Messages import write_log, print_colored
from SITLib.Mylogger import MyTxtLogger

logger = MyTxtLogger(sys.argv[1])

system_log = os.path.join(logger.log_path, "Nvme_Problem_Location_Log", "system_log")
disk_error_location_log = os.path.join(logger.log_path, "Nvme_Problem_Location_Log", "disk_error_location_log")
fio_log = os.path.join(logger.log_path, "Nvme_Problem_Location_Log", "fio_log")
collect_tool_log = os.path.join(logger.log_path, "Nvme_Problem_Location_Log", "run_collect_tool_log")
for log_path in [system_log, disk_error_location_log, fio_log, collect_tool_log]:
    if not os.path.exists(log_path):
        os.makedirs(log_path)

error_log = os.path.join(logger.log_path, "Nvme_Problem_Location_Log", "error.log")

loop=int(get_config("Nvme_Problem_Location_Log","loop"))
stress_list = [i for i in range(1, loop+1)]
do_fio = get_config("Nvme_Problem_Location_Log","do_fio").lower().strip()

def get_different_manufacturer_disk_log(hdd,loop=""):
    hdd = hdd.strip()
    disk_type = execute_cmd(f''' nvme list|grep "{hdd}" ''')[1]
    disk_model = disk_type.split()[2]
    execute_cmd(f''' chmod 777 -R {TOOL_PATH}''')
    if "DAPUSTOR" in disk_type:
        tool_path = os.path.join(TOOL_PATH, "dptool_x86_v1.0.1")
        if loop == "":
            log_path = os.path.join(disk_error_location_log, "DAPUSTOR")
        else:
            log_path = os.path.join(disk_error_location_log, "DAPUSTOR", str(loop))
        if not os.path.exists(log_path):
            os.makedirs(log_path) 
        cmd = f''' cd {log_path};{tool_path} get-dialog {hdd}'''
        return cmd
    elif disk_model.startswith("RP"):
        tmp = hdd.split("/")[-1]
        if loop == "":
            log_path = os.path.join(disk_error_location_log, "UnionMemory", tmp)
        else:
            log_path = os.path.join(disk_error_location_log, "UnionMemory", str(loop), tmp)
        if not os.path.exists(log_path):
            os.makedirs(log_path) 
        cmd = f''' umtool log -d {tmp} -a;cp -rf /opt/umis/{tmp}_* {log_path}/'''
        return cmd
    return ""

def get_different_manufacturer_disk_rate(hdd):
    hdd = hdd.strip()
    disk_type = execute_cmd(f''' nvme list|grep "{hdd}" ''')[1]
    disk_model = disk_type.split()[2]
    if disk_model in ["RP2A43T2RK004VX","DPRD3104T0T603T2000","DPJD3104T0TG03T8000","DPRD3104T0T603T8000"]:
        rate = "2700m,2675m"
    elif disk_model in ["RP2A36T4RK004VX","RP2A37T6RK004LX","RP2A23T2RK004VX", "RP2A26T4RK004VX","RP2A27T6RK004LX"]:
        rate = "3550m,2250m"
    elif disk_model in ["DPJD3108T0TF06T4000","DPRD3108T0T507T6000"]:
        rate = "3700m,2850m"
    elif disk_model in ["RP2A23T8RK004LX","RP2A43T8RK004LX"]:
        rate = "3500m,1000m"
    elif disk_model in ["DPJD3104T0TG03T2000"]:
        rate = "2700m,2600m"
    elif disk_model in ["DPJD3108T0TF07T6000"]:
        rate = "3700m,3500m"
    else:
        rate = "3550m,2250m"
    return rate


class FWSTRESS():

    def __init__(self):
        self.system_hdd = get_system_hdd()
        self.list_all_hdd = get_all_nvme()
        self.error_list = []
        # self.check_fields = "Critical warning/Composite Temperature/Available Spare/Available Spare Threshold/Percentage Used/Data Units Read/Data Units Written/Host Read Commands/Host Write Commands/Controller Busy Time/Power Cycles/ Power on hours/Unsafe shutdowns/Media and Data Integrity Errors/Number of Error Information Log Entries"
        # self.check_fields_list = self.check_fields.split("/")
        if self.system_hdd in self.list_all_hdd:
            self.list_all_hdd.remove(self.system_hdd)

    def run(self):
        clear_log()
        #do fio
        if do_fio == "yes":
            for value in stress_list:
                self.error_list = []
                print_colored(f'''====================START {value} TEST WITH FIO=============================''',YELLOW)
                logger.info(f'''====================START {value} TEST WITH FIO=============================''')
                job_list = []
                for hdd in self.list_all_hdd:
                    tmp = hdd.split("/")[-1]
                    rate = get_different_manufacturer_disk_rate(hdd)
                    # cmd = f''' fio --name=Stress_{tmp} --rw=rw --direct=1 --ioengine=libaio --numjobs=1 --filename={hdd} --bs=1024k --iodepth=32 --runtime=3000 --time_based --group_reporting --rate={rate} >> {fio_log}/{tmp}.log'''
                    cmd = f''' fio --name=Stress_{tmp} --rw=rw --direct=1 --ioengine=libaio --numjobs=1 --filename={hdd} --bs=1024k --iodepth=32 --runtime=60 --time_based --group_reporting --rate={rate} >> {fio_log}/{value}_{tmp}.log'''
                    print(cmd)
                    write_log(cmd ,os.path.join(fio_log,f"{value}_{tmp}.log"))
                    p = threading.Thread(target=execute_cmd, args=(cmd,))
                    job_list.append(p)
                msg = "start do fio"
                print_colored(f'''{msg}''',YELLOW)
                logger.info(f'''{msg}''')
                for p in job_list:
                    p.start()
                for p in job_list:
                    p.join()
                msg = "do fio complete"
                print_colored(f'''{msg}''',YELLOW)
                logger.info(f'''{msg}''')
            #collect error location log
            msg = "collect error location log"
            print_colored(f'''{msg}''',YELLOW)
            logger.info(f'''{msg}''')
            for hdd in self.list_all_hdd:
                tmp = hdd.split("/")[-1]
                log_path = os.path.join(collect_tool_log, f"{value}_{tmp}.log")
                cmd = get_different_manufacturer_disk_log(hdd)
                code,ret = execute_cmd(cmd)
                if cmd == "":
                    code = 1
                    ret = f"{hdd}: Currently not compatible with this hard drive manufacturer"
                    cmd = ret
                if code == 0:
                    print_colored(cmd, GREEN)
                    logger.info(f"{cmd} ... PASS")
                else:
                    print_colored(cmd, RED)
                    logger.info(f"{cmd} ... FAIL")
                    self.error_list.append(f"{cmd} ... FAIL")
                msg = f'''================nvme error location log:{cmd}================'''
                write_log(msg, log_path)
                write_log(ret, log_path)
                write_log("\n", log_path)
            print_colored(f'''====================END {value} TEST WITH FIO=============================''',YELLOW)
            logger.info(f'''====================END {value} TEST WITH FIO=============================''')
            if self.error_list:
                msg = f"error loop:loop{value}"
                write_log(msg,error_log)
                write_log(self.error_list,error_log)
                print_colored(f"there are some errors in {value} loop,pls see {error_log} for detail", RED)
        else:
            for value in stress_list:
                self.error_list = []
                print_colored(f'''====================START {value} TEST WITHOUT FIO=============================''',YELLOW)
                logger.info(f'''====================START {value} TEST WITHOUT FIO=============================''')
                msg = "collect error location log"
                print_colored(f'''{msg}''',YELLOW)
                logger.info(f'''{msg}''')
                for hdd in self.list_all_hdd:
                    tmp = hdd.split("/")[-1]
                    log_path = os.path.join(collect_tool_log, f"{value}_{tmp}.log")
                    cmd = get_different_manufacturer_disk_log(hdd, value)
                    code,ret = execute_cmd(cmd)
                    if cmd == "":
                        code = 1
                        ret = f"{hdd}: Currently not compatible with this hard drive manufacturer"
                        cmd = ret
                    if code == 0:
                        print_colored(cmd, GREEN)
                        logger.info(f"{cmd} ... PASS")
                    else:
                        print_colored(cmd, RED)
                        logger.info(f"{cmd} ... FAIL")
                        self.error_list.append(f"{cmd} ... FAIL")
                    msg = f'''================nvme error location log:{cmd}================'''
                    write_log(msg, log_path)
                    write_log(ret, log_path)
                    write_log("\n", log_path)
                print_colored(f'''====================END {value} TEST WITH FIO=============================''',YELLOW)
                logger.info(f'''====================END {value} TEST WITH FIO=============================''')
                if self.error_list:
                    msg = f"error loop:loop{value}"
                    write_log(msg,error_log)
                    write_log(self.error_list,error_log)
                    print_colored(f"there are some errors in {value} loop,pls see {error_log} for detail", RED)
        collect_log(system_log)

if __name__ == '__main__':
    run_test = FWSTRESS()
    run_test.run()