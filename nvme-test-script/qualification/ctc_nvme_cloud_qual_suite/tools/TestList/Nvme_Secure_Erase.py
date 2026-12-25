# import os
# import sys
# import threading

# def add_upper_levels_to_sys_path(levels):
#     current_path = os.path.dirname(os.path.realpath(__file__))
#     for _ in range(levels):
#         current_path = os.path.abspath(os.path.join(current_path, ".."))
#         sys.path.append(current_path)
# add_upper_levels_to_sys_path(1) # 调用函数来添加多个上层路径到sys.path

# from SITLib.utils import execute_cmd, get_split_by_LF, get_config
# from SITLib.Commcheck import get_system_hdd, get_all_nvme, get_disk_smart, collect_black_log, get_now_time, iostat_record, power_off_nvme, power_on_nvme, collect_log, clear_log
# from SITLib.Parameter import *
# from SITLib.Messages import write_log, print_colored
# from SITLib.Mylogger import MyTxtLogger

# logger = MyTxtLogger(sys.argv[1])

# system_log = os.path.join(logger.log_path, "Nvme_Secure_Erase", "system_log")
# for log_path in [system_log]:
#     if not os.path.exists(log_path):
#         os.makedirs(log_path)

# error_log = os.path.join(logger.log_path, "Nvme_Secure_Erase", "error.log")

# 1. 执行dd if=/dev/urandom of=/dev/sdx bs=512  count=1000往被测盘起始位置的1000个扇区写入随机数据
# 2. 执行dd if=/dev/sdx of=/root/test1 bs=512 count=1000将被测盘起始位置的1000个扇区的数据拷贝至test1文件里
# 3. 执行dd if=/dev/urandom of=/dev/sdx bs=512 seek=maxLBA数-1000 count=1000往被测盘末尾1000个扇区写入随机数据
# 4. 执行dd if=/dev/sdx of=/root/test2 bs=512 skip=maxLBA数-1000 count=1000将被测盘被测盘末尾1000个扇区的数据拷贝至test2文件里；
# 5.执行od -x test1, od -x test2 查询两个文件是否存在非0数据。

# 系统下使用指令fdisk -l /dev/sdb 确认maxLBA数

# 6、nvme 或者hdparm 格式化
 
# 7.执行指令再次将被测盘开始和末尾1000个扇区的数据分别拷贝至test3和test4里

# #dd if=/dev/sdx of=/root/test3 bs=512 count=1000

# #dd if=/dev/sdx of=/root/test4 bs=512 skip=maxLBA-1000 count=1000
# 8. 执行指令查询SSD是否存在非0数据

# #od -x test3

# #od -x test4

# class FWSTRESS():

#     def __init__(self):
#         self.system_hdd = get_system_hdd()
#         self.list_all_hdd = get_all_nvme()
#         self.error_list = []
#         if self.system_hdd in self.list_all_hdd:
#             self.list_all_hdd.remove(self.system_hdd)

#     def run(self):
#         clear_log()

#         collect_log(system_log)

# if __name__ == '__main__':
#     run_test = FWSTRESS()
#     run_test.run()