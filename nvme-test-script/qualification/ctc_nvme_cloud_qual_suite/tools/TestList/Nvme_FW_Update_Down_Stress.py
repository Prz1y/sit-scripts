import threading
import time
import os
import sys
import csv
from multiprocessing import Process
def add_upper_levels_to_sys_path(levels):
    current_path = os.path.dirname(os.path.realpath(__file__))
    for _ in range(levels):
        current_path = os.path.abspath(os.path.join(current_path, ".."))
        sys.path.append(current_path)
add_upper_levels_to_sys_path(1) # 调用函数来添加多个上层路径到sys.path

from SITLib.utils import execute_cmd, get_split_by_LF, get_config
from SITLib.Commcheck import get_system_hdd, get_all_nvme, get_disk_smart, collect_black_log, get_now_time, iostat_record, power_off_nvme, power_on_nvme,  collect_log, clear_log
from SITLib.Parameter import *
from SITLib.Messages import write_log, print_colored

from SITLib.Mylogger import MyTxtLogger

logger = MyTxtLogger(sys.argv[1])


loop=int(get_config("Nvme_FW_Update_Down_Stress","loop"))
stress_list = [i for i in range(1, loop+1)]
fio_flag = get_config("Nvme_FW_Update_Down_Stress","do_fio").strip().lower()

system_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress", "system_log")
smart_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress", "smart_log")
black_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress", "black_log")
fw_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress", "fw_log")
write_read_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress", "write_read_log")
iostat_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress","iostat_log")
init_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress","init_log")
fio_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress","fio_log")
fw_check_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress","fw_check.log")
for log_path in [system_log, smart_log, black_log, fw_log, write_read_log, iostat_log, init_log, fio_log]:
    if not os.path.exists(log_path):
        os.makedirs(log_path)

execute_cmd(f''' chmod 777 -R {FW_TOOL}''')
error_log = os.path.join(logger.log_path, "Nvme_FW_Update_Down_Stress", "error.log")



class FWSTRESS():

    def __init__(self):
        self.system_hdd = get_system_hdd()
        self.list_all_hdd = get_all_nvme()
        self.list_all_hdd.remove(self.system_hdd)
        self.error_list = []
        if self.system_hdd in self.list_all_hdd:
            self.list_all_hdd.remove(self.system_hdd)
        clear_log()
        self.collect_all_log()
        
    
    def collect_all_log(self, flag=0):
        #smart log
        if flag == 0:
            smart_log_path = os.path.join(smart_log,"initial_smart.log")
        else:
            smart_log_path = os.path.join(smart_log,"end_smart.log")
        for hdd in self.list_all_hdd:
            get_disk_smart(hdd, smart_log_path)
        #black log
        if flag == 0:
            black_file_path = os.path.join(black_log, "initial_bmcblackinfo.tar.gz")
        else:
            black_file_path = os.path.join(black_log, "end_bmcblackinfo.tar.gz")
        collect_black_log(black_file_path)
        #fw vserion
        if flag == 0:
            fw_version_log = os.path.join(fw_log, "initial_fw.log")
            ret = execute_cmd(''' nvme list|awk '{{print $1" : "$NF}}' ''')[1]
            write_log(ret, fw_version_log)
    
    def query_fw_version(self,hdd):
        cmd = f'''  nvme list |grep -i "{hdd}"| awk '{{print $NF}}' '''
        fw_version = execute_cmd(cmd)[1]
        return fw_version
    
    def get_param_from_config(self,match_model,flag="update"):

        job_list = []
        file_name = os.path.join(UPPER_PATH, "NVMNE_Config.csv")
        find_flag = False
        
        with open(file_name, newline='', encoding='utf-8') as csvfile:
            csv_reader = csv.reader(csvfile)
            next(csv_reader)
            for row in csv_reader:
                if not row:
                    continue
                low_fw_file=row[0]
                low_fw_version=row[1]
                high_fw_file=row[2]
                high_fw_version=row[3]
                hdd_model=row[4]
                if hdd_model in match_model:
                    find_flag = True
                    break
        if not find_flag:
            return "","",""    
        if flag == "update":
            return high_fw_file,high_fw_version,hdd_model
        else:
            return low_fw_file,low_fw_version,hdd_model
    
    def get_diff_hdd_job(self, flag="update"):
        job_list = []
        hdd_list = []
        for hdd in self.list_all_hdd:
            match_model = execute_cmd(f''' nvme list |grep "{hdd}" ''')[1]
            high_fw_file,high_fw_version,hdd_model = self.get_param_from_config(match_model, flag)
            if "DAPUSTOR" in match_model:
                update_tool = os.path.join(TOOL_PATH,"dapu_FF002100_custom")
            elif hdd_model.startswith("RP"):
                update_tool = os.path.join(TOOL_PATH,"yilian_8030_custom")
            else:
                # print(f"{hdd} skip!!!!!")
                continue
            high_fw_file_path = os.path.join(FW_TOOL, high_fw_file)
            cmd = f''' cd {update_tool}; sh update.sh {high_fw_file_path} {high_fw_version} {hdd_model}'''
            job_list.append(cmd)
            hdd_list.append(hdd)
        return job_list,hdd_list
    
    def get_expect_fw(self,flag="update"):
        fw_dict = {}
        for hdd in self.list_all_hdd:
            match_model = execute_cmd(f''' nvme list |grep "{hdd}" ''')[1]
            _,fw_version,_ = self.get_param_from_config(match_model,flag)
            fw_dict[hdd] = fw_version
        return fw_dict
    
    def update_down_fw(self,cmd,hdd,loop,flag="update"):
        
        hdd = hdd.split("/")[-1]
        fw_log_path = os.path.join(fw_log,f"{loop}_{hdd}.log")
        cmd = f"{cmd} >> {fw_log_path}"
        write_log(cmd, fw_log_path)
        start_time = get_now_time()
        if flag == "update":
            write_log(f"------------{start_time}:LOOP {loop} START FW UPDATE------------\n", fw_log_path)
            execute_cmd(cmd)
            end_time = get_now_time()
            write_log(f"------------{end_time}:LOOP {loop} END FW UPDATE------------\n", fw_log_path)
        else:
            write_log(f"------------{start_time}:LOOP {loop} START FW DOWNGRADE------------\n", fw_log_path)
            execute_cmd(cmd)
            end_time = get_now_time()
            write_log(f"------------{end_time}:LOOP {loop} END FW DOWNGRADE------------\n", fw_log_path)
    
    def init_nvme(self):

        #erase nvme
        for hdd in self.list_all_hdd:
            cmd = f'''nvme format {hdd} -s 1 '''
            execute_cmd(cmd)

        # #seq
        # fio_list = []
        # for hdd in self.list_all_hdd:
        #     tmp = hdd.split("/")[-1]
        #     cmd =   f'''fio --ioengine=libaio --direct=1 --thread --norandommap --filename={hdd} ''' \
        #             f'''--name=init_seq --rw=write --bs=128k --numjobs=1 --iodepth=32 --loops=3 ''' \
        #             f'''--output={init_log}/{loop}_{tmp}_seq_init.log'''
        #     p = Process(target=execute_cmd, args=(cmd,))
        #     fio_list.append(p)
        # for p in fio_list:
        #     p.start()
        # for p in fio_list:
        #     p.join()
        
        fio_list = []
        #rand
        for hdd in self.list_all_hdd:
            tmp = hdd.split("/")[-1]
            cmd =   f'''fio --ioengine=libaio --direct=1 --thread --norandommap --filename={hdd} ''' \
                    f'''--name=init_rand --rw=randwrite --bs=4k --numjobs=8 --iodepth=32 --loops=2 ''' \
                    f'''--output={init_log}/{tmp}_rand_init.log'''
            p = Process(target=execute_cmd, args=(cmd,))
            fio_list.append(p)
        for p in fio_list:
            p.start()
        for p in fio_list:
            p.join()
    
    def do_fio(self, loop, rw="randwrite"):
        fio_list = []
        for hdd in self.list_all_hdd:
            tmp = hdd.split("/")[-1]
            cmd =   f'''fio --ioengine=libaio --direct=1 --thread --norandommap --filename={hdd} ''' \
                    f'''--name=fio_stress --rw={rw} --bs=4k --numjobs=4 --iodepth=32  --runtime=1000 --time_based --group_reporting ''' \
                    f'''--output={fio_log}/{loop}_{tmp}_{rw}.log'''
            p = Process(target=execute_cmd, args=(cmd,))
            fio_list.append(p)
        for p in fio_list:
            p.start()
        for p in fio_list:
            p.join()
    
    def kill_fio(self):
        execute_cmd(''' pkill -f fio''')
        ret = execute_cmd(''' ps -aux|grep fio |grep -v grep''')[1]
        if ret:
            execute_cmd(''' pkill -f fio''')
    
    def pre_deal(self):
        self.kill_fio()
        cmd_list,hdd_list = self.get_diff_hdd_job("downgrade")
        job_list = []
        for cmd,hdd in zip(cmd_list,hdd_list):
            # print(222222222)
            # print(cmd)
            p = threading.Thread(target=execute_cmd, args=(cmd, ))
            job_list.append(p)
        for p in job_list:
            p.start()
        for p in job_list:
            p.join()

    def run(self):
        msg = "start pre deal,pls wait..."
        print_colored(msg, YELLOW)
        logger.info(f"{msg}")
        self.pre_deal()
        for value in stress_list:
            print_colored(f'''====================START {value} TEST=============================''',YELLOW)
            logger.info(f'''====================START {value} TEST=============================''')
            self.error_list = []
            fw_log_path = os.path.join(fw_log, f"{value}_fw.log")
            iostat_log_path = os.path.join(iostat_log, f"{value}_update_fw_iostat.log")
            cmd_list,hdd_list = self.get_diff_hdd_job()
            if fio_flag == "yes":
                #init
                if value == 1:
                    msg = "start nvme init"
                    print_colored(msg, YELLOW)
                    logger.info(f"{msg}")
                    self.init_nvme()
                #do fio
                msg = "start do fio"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                iostat_log_path = os.path.join(iostat_log, f"{value}_iostat.log")
                p_iostat = Process(target=iostat_record, args=(iostat_log_path, 500))
                # p_iostat = Process(target=iostat_record, args=(iostat_log_path, 200))
                p_iostat.start()
                p_fio = Process(target=self.do_fio, args=(value,))
                p_fio.start()
            #update fw
            msg = "start update fw"
            print_colored(msg, YELLOW)
            logger.info(f"{msg}")
            # cmd_list,hdd_list = self.get_diff_hdd_job()
            job_list = []
            for cmd,hdd in zip(cmd_list,hdd_list):
                p = Process(target=self.update_down_fw, args=(cmd,hdd,value))
                job_list.append(p)
            for p in job_list:
                p.start()
            for p in job_list:
                p.join()

            if fio_flag == "yes":
                #stop fio
                msg = "stop fio"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                self.kill_fio()
                time.sleep(10)

            #check fw
            msg = "start check fw"
            print_colored(msg, YELLOW)
            logger.info(f"{msg}")
            fw_dict = self.get_expect_fw()
            for hdd in hdd_list:
                expect_fw = fw_dict[hdd]
                current_fw = self.query_fw_version(hdd)
                msg = f"after update fw,{hdd} current fw is {current_fw}, expect to be {expect_fw},check fw"
                write_log(msg,fw_check_log)
                if expect_fw.strip() == current_fw.strip():
                    print_colored(msg, GREEN)
                    logger.info(f"{msg} ... PASS")
                else:
                    print_colored(msg, RED)
                    logger.info(f"{msg} ... FAIL")
                    self.error_list.append(f"{msg} ... FAIL")
            cmd_list,hdd_list = self.get_diff_hdd_job("downgrade")
            if fio_flag == "yes":
                #do fio
                msg = "start do fio"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                p_fio = threading.Thread(target=self.do_fio, args=(value,"randread",))
                p_fio.start()
            else:
                ###dd
                msg = "start do dd"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                dd_list = []
                for hdd in self.list_all_hdd:
                    tmp = hdd.split("/")[-1]
                    dd_path = os.path.join(write_read_log, f"{value}_{tmp}.log")
                    cmd = f''' dd if={hdd} of=/root/test{tmp}.log count=1000 bs=1024k >> {dd_path}'''
                    msg = f"after update fw,do dd:{cmd}"
                    write_log(msg, dd_path)
                    p = threading.Thread(target=execute_cmd, args=(cmd,))
                    dd_list.append(p)
                for p in dd_list:
                    p.start()
                iostat_record(iostat_log_path, 60)
                for p in dd_list:
                    p.join()
                ####power off and on nvme
                msg = "start power off and on nvme"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                for hdd in self.list_all_hdd:
                    slotID = power_off_nvme(hdd)
                    time.sleep(10)
                    power_on_nvme(hdd, slotID)
                    time.sleep(10)
                #check fw
                msg = "start check fw"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                for hdd in hdd_list:
                    expect_fw = fw_dict[hdd]
                    current_fw = self.query_fw_version(hdd)
                    msg = f"after power off/on nvme,{hdd} current fw is {current_fw}, expect to be {expect_fw},check fw"
                    write_log(msg,fw_check_log)
                    if expect_fw.strip() == current_fw.strip():
                        print_colored(msg, GREEN)
                        logger.info(f"{msg} ... PASS")
                    else:
                        print_colored(msg, RED)
                        logger.info(f"{msg} ... FAIL")
                        self.error_list.append(f"{msg} ... FAIL")
            #downgrade fw
            msg = "start downgrade fw"
            print_colored(msg, YELLOW)
            logger.info(f"{msg}")
            # cmd_list,hdd_list = self.get_diff_hdd_job("downgrade")
            job_list = []
            for cmd,hdd in zip(cmd_list,hdd_list):
                p = Process(target=self.update_down_fw, args=(cmd,hdd,value,"downgrade"))
                job_list.append(p)
            for p in job_list:
                p.start()
            for p in job_list:
                p.join()

            if fio_flag == "yes":
                #stop fio
                msg = "stop fio"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                self.kill_fio()
                time.sleep(10)
            #check fw
            msg = "start check fw"
            print_colored(msg, YELLOW)
            logger.info(f"{msg}")
            fw_dict = self.get_expect_fw("downgrade")
            for hdd in hdd_list:
                expect_fw = fw_dict[hdd]
                current_fw = self.query_fw_version(hdd)
                msg = f"after downgrade fw,{hdd} current fw is {current_fw}, expect to be {expect_fw},check fw"
                write_log(msg,fw_check_log)
                if expect_fw.strip() == current_fw.strip():
                    print_colored(msg, GREEN)
                    logger.info(f"{msg} ... PASS")
                else:
                    print_colored(msg, RED)
                    logger.info(f"{msg} ... FAIL")
                    self.error_list.append(f"{msg} ... FAIL")
            if fio_flag == "yes":
                msg = "waiting for iostat to end"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                ret = execute_cmd(''' ps -aux|grep iostat|grep -v grep''')[1]
                if ret:
                    p_iostat.join()
            else:
                ###dd
                msg = "start do dd"
                print_colored(msg, YELLOW)
                logger.info(f"{msg}")
                dd_list = []
                for hdd in self.list_all_hdd:
                    tmp = hdd.split("/")[-1]
                    dd_path = os.path.join(write_read_log, f"{value}_{tmp}.log")
                    cmd = f''' dd if={hdd} of=/root/test{tmp}.log count=1000 bs=1024k >> {dd_path}'''
                    msg = f"after downgrade fw,do dd:{cmd}"
                    write_log(msg, dd_path)
                    p = threading.Thread(target=execute_cmd, args=(cmd,))
                    dd_list.append(p)
                for p in dd_list:
                    p.start()
                iostat_log_path = os.path.join(iostat_log, f"{value}_downgrade_fw_iostat.log")
                iostat_record(iostat_log_path, 60)
                for p in dd_list:
                    p.join()
            print_colored(f'''====================END {value} TEST=============================''',YELLOW)
            logger.info(f'''====================END {value} TEST=============================''')
            if self.error_list:
                msg = f"error loop:loop{value}"
                write_log(msg,error_log)
                write_log(self.error_list,error_log)
                print_colored(f"there are some errors in {value} loop,pls see {error_log} for detail", RED)
        self.collect_all_log(1)
        collect_log(system_log)
            


if __name__ == '__main__':
    run_test = FWSTRESS()
    run_test.run()