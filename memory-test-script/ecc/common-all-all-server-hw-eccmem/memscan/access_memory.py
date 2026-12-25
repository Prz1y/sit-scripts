#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-23 10:20
#
# Filename: access_memory.py
#
# Description:
#
# =============================================================================
"""
import mmap
import os
import re
import struct
import time
import signal
from multiprocessing import Pool

from libcommon import config as cfg
from libcommon.cmder import shell_execute
from libcommon.config import logger


def process_execute(cmd):
    """
    执行cmd命令，执行成功则打印cmd
    :param cmd:
    :return:
    """
    std_out = shell_execute(cmd)
    # 如果错误码为0表明执行成功，打印日志
    if std_out is not None:
        logger.info("cmd: %s execute success" % (cmd))
        return 0
    return -1


def file_exist(path):
    """
    查看文件是否存在
    :param path:
    :return:
    """
    exist = os.path.exists(path)
    # 如果存在打印信息，返回True
    if exist:
        logger.info("%s exist" % (path))
        return True
    # 不存在打印信息返回False
    else:
        logger.warning("%s not exist" % (path))
        return False


def split_region(region_list, split_threshold, fileview_path, module_name):
    """
    用于计算每个扫描区间的范围，如果范围大于一定的阈值，对区间进行拆分，提高扫描速率
    :param region_list:
    :param split_threshold:
    :param fileview_path:
    :return:
    """
    if split_threshold <= 0:
        logger.error("threshold fault %s" % (split_threshold))
        raise ValueError("split_threshold is %s" % (split_threshold))
    # 用来存放划分好的区域,并返回重新划分的区域
    cmd_list = []
    # 如果区间为空，返回空
    if not region_list:
        return cmd_list
    # 将所有区间进行阈值判断，小于不作处理，大于拆分
    for scan_region in region_list:
        # 当区间长度大于阈值时，将该区间划分的区域临时存放在temp_list下，后合并进cmd_list
        temp_list = []
        # 将输入进来的字符串类型转成整型进行大小比较
        start = int(scan_region[0], 16)
        end = int(scan_region[1], 16)
        diff = end - start
        # 如果范围大于阈值，则对该范围进行划分，否则不划分
        if diff >= split_threshold:
            # 根据阈值将范围内的区域划分区间
            for mem_start in range(start, end, split_threshold):
                # 如果最后划分超出最大值，将其设置成最大值
                if (mem_start + split_threshold) > end:
                    mem_end = end
                # 没有超出最大值正常划分区域
                else:
                    mem_end = mem_start + split_threshold
                # 拼接出要执行的cmd命令
                pcmd = "%s /dev/%s %s %s read" % (fileview_path,
                                                  module_name,
                                                  hex(mem_start),
                                                  hex(mem_end))
                temp_list.append(pcmd)
            cmd_list.extend(temp_list)
        # 如果区域不大于阈值，则不进行处理，拼接好cmd执行命令后，进行合并
        else:
            pcmd = "%s /dev/%s %s %s read" % (fileview_path,
                                              module_name,
                                              scan_region[0],
                                              scan_region[1])
            cmd_list.append(pcmd)
    return cmd_list


def int_to_hex(mem_region_list):
    """
    用来将整数类型转换成16进制
    :param mem_region_list:
    :return:
    """
    temp_addr_list = []
    for mem_region in mem_region_list:
        temp_addr_list.append([hex(mem_region[0]), hex(mem_region[1])])
    return temp_addr_list


def split_no_poison(start_addr, end_addr, mem_region_list):
    """
    根据起始和结束地址进行空间划分
    :param start_addr:
    :param end_addr:
    :param mem_region_list:
    :return:scan_region可以扫描区域
    """
    temp_addr_list = mem_region_list
    # 用来统计最后生成的扫描范围的列表
    scan_region = []
    # 如果为空，直接则返回
    if temp_addr_list:
        if not temp_addr_list[0]:
            return scan_region
    else:
        return scan_region
    # 遍历每一个非保留区间，进行去除
    for lis in temp_addr_list:
        # 用来存放每次可划分的子扫描范围
        temp_list = []
        # 如果起始地址小于扫描区间的起始地址
        if start_addr < lis[0]:
            # 在起始地址小于扫描区间起始地址的情况下，如果结束地址小于非保留区间起始地址，则跳过
            if end_addr < lis[0]:
                continue
            # 在起始地址小于扫描区间起始地址的情况下，如果结束地址位于扫描区间范围内，则将起始地址和结束地址添加进列表
            elif lis[0] <= end_addr <= lis[1]:
                temp_list.append(hex(lis[0]))
                temp_list.append(hex(end_addr))
            # 在结束地址大于扫描区间结束地址的情况下，添加扫描区间的起始和结束地址
            else:
                temp_list.append(hex(lis[0]))
                temp_list.append(hex(lis[1]))
        # 如果起始地址处于非保留区间之间
        elif lis[0] <= start_addr <= lis[1]:
            # 添加起始地址
            temp_list.append(hex(start_addr))
            # 如果结束地址小于扫描区间结束地址，添加结束地址
            if end_addr <= lis[1]:
                temp_list.append(hex(end_addr))
            # 如果结束地址大于扫描区间结束地址，则添加扫描区间结束地址
            else:
                temp_list.append(hex(lis[1]))
        # 如果起始地址大于扫描区间的结束地址，跳过
        else:
            continue
        scan_region.append(temp_list)
    return scan_region


def scan_read_write_choose(string_param):
    """
    进行扫描读或者扫描写的入口函数，实现mmap映射以及数据的读写
    :param string_param:
    :return:
    """
    hex_to_int = 16
    # 以下是参数解析后的各变量的位置
    p_type = 4
    p_file = 1
    p_content = 5
    p_start = 2
    p_end = 3
    # 根据传进的字符串，筛选出需要的参数
    # string_param = '/sf/modules/memmap /dev/kkmmap 0x200000000 0x280000000 read'
    param_list = string_param.split(" ")
    start_addr = (int(param_list[p_start], hex_to_int) //
                  cfg.PAGE_SIZE) * cfg.PAGE_SIZE
    offset = start_addr % cfg.PAGE_SIZE
    end_addr = int(param_list[p_end], hex_to_int)
    size = end_addr - start_addr
    handel_type = param_list[p_type]
    # 获取文件
    dev_file = param_list[p_file]
    # 做文件是否存在判断
    if not file_exist(dev_file):
        return None
    # 存在了再继续
    mem_file = os.open(dev_file, os.O_RDWR)
    mapped_memory = mmap.mmap(mem_file, size, mmap.MAP_SHARED,
                              mmap.PROT_READ | mmap.PROT_WRITE, 0, start_addr)
    # 做偏移
    mapped_memory.seek(offset)
    if handel_type == "read":
        try:
            scan_read(mapped_memory, size)
        except OSError as ex:
            logger.error(ex)
    else:
        content = param_list[p_content]
        try:
            scan_write(mapped_memory, content)
        except OSError as ex:
            logger.error(ex)
    mapped_memory.close()
    os.close(mem_file)


def scan_read(mapped_memory, size):
    """
    扫描读的函数
    :param mapped_memory:
    :param size:
    :return:
    """
    # 延时1微秒
    sleep_us = 0.000001
    cycle = size // cfg.PAGE_SIZE
    remain = size % cfg.PAGE_SIZE
    for i in range(cycle):
        mapped_memory.read(cfg.PAGE_SIZE)
        time.sleep(sleep_us)
    mapped_memory.read(remain)
    logger.info("scan_read")


def scan_write(mapped_memory, content):
    """
    扫描写的函数
    :param mapped_memory:
    :param content:
    :return:
    """
    hex_to_int = 16
    # 每次写入的字节数，为4字节
    content_byte = 4
    write_time = cfg.PAGE_SIZE / content_byte
    for i in range(write_time):
        byte_data = struct.pack('<I', int(content, hex_to_int))
        mapped_memory.write(byte_data)


def clear_queue(process_queue):
    """
    清空队列，保证每次循环队列是空的，保证计数
    :param process_queue:
    :return:
    """
    while True:
        if not process_queue.empty():
            process_queue.get()
        else:
            break
    return process_queue


def fa_signal_handler(signum, _):
    """
    主进程接收到siguser1后，会将全局变量置1
    :param signum:
    :param _:
    :return:
    """
    cfg.PROCESS_SIGUSR1 = 1
    logger.info("fa_signal_handler -- %s" % cfg.PROCESS_SIGUSR1)


def child_func(run_cmd):
    """
    子进程函数的构造，用于在主进程中执行
    :param run_cmd:
    :return:
    """
    logger.info("excute %s start", run_cmd)
    scan_read_write_choose(run_cmd)
    cfg.PROCESS_QUEUE.put(True)


def get_process_info(process_type):
    """
    用于从全局变量获取有关多进程的参数
    :param process_type:
    :return:
    """
    if process_type == "queue":
        return cfg.PROCESS_QUEUE.qsize()
    else:
        return cfg.PROCESS_SIGUSR1


def reset_process_param():
    """
    将全局重置回去，下次扫描会用到
    :return:
    """
    cfg.PROCESS_QUEUE = clear_queue(cfg.PROCESS_QUEUE)
    cfg.PROCESS_SIGUSR1 = 0


def process_scan(run_cmd_list, p_num):
    """
    采用多进程方式扫描
    :param run_cmd_list:
    :param p_num:
    :return:
    """
    process = None
    try:
        start = time.time()
        signal.signal(signal.SIGUSR1, fa_signal_handler)
        if not run_cmd_list:
            logger.error("run_cmd_list is %s" % (run_cmd_list))
        else:
            # 根据进程数申请进程池
            process = Pool(p_num)
            # 遍历cmd推进执行函数中
            for run_cmd in run_cmd_list:
                # 循环执行子进程
                process.apply_async(child_func, args=(run_cmd,))
            # 如果主进程被siguser1，则继续执行
            while True:
                time.sleep(3)
                # 遍历子进程pid，如果有pid不存在，表示程序正常运行结束
                if get_process_info("queue") == len(run_cmd_list):
                    cfg.CYCLE = None
                    break
                # 如果主进程被siguser1，则走停止逻辑
                if get_process_info("siguser1") == 1:
                    process.terminate()
                    cfg.CYCLE = "goon"
                    logger.info("siguser1")
                    break
            # 等待结束
            process.close()
            process.join()
            # 将全局重置回去，下次扫描会用到
            reset_process_param()
            end = time.time()
            # 用于以几时几分几秒格式计算输出
            minuate, second = divmod(end - start, 60)
            hour, minuate = divmod(minuate, 60)
            logger.info("start : %s end : %s total time : %s --%02dh:%02dm:%02ds"
                    % (start, end, str(end - start), hour, minuate, second))
    except KeyboardInterrupt:
        logger.warning("[主进程] 收到中断信号，终止 mem_scan 扫描进程...")
        if process:
            process.terminate()
        raise  # Re-raise to allow upper level handling
        
    except Exception as e:
        logger.error(f"Unexpected error in mem_scan: {str(e)}", exc_info=True)
        if process:
            process.terminate()
        raise


def addr_split(mem_list):
    """
    #lis形如0xbffe0000-0xbfffffff分解成起始和结束两种地址
    返回对应的16进制[0xbffe0000,0xbfffffff]
    :param reserve_list:
    :return:
    """
    result_addr_list = []
    hex_to_int = 16
    # 如果list为空，直接返回
    if not mem_list:
        return result_addr_list
    # 遍历每一个内存区间，循环处理
    for mem in mem_list:
        lis = mem.split("-")
        # 如果list长度小于2，表明格式与预期不符合
        if len(lis) < 2:
            logger.error("fault meminfo %s" % (mem_list))
            continue
        else:
            try:
                addr_start = lis[0].strip()
                addr_end = lis[1].strip()
            except IndexError as error:
                logger.error(error)
                return result_addr_list
            result_addr_list.append([int(addr_start, hex_to_int),
                                     int(addr_end, hex_to_int)])
    return result_addr_list


def sort_addr(poison_file, pagesize):
    """
    读取poison_file将里面的所有地址，划分区域后，添加到最终的结果列表中
    :param poison_file:
    :param pagesize:
    :return:已经隔离的区域的结果列表
    """
    int_list = []
    int_to_hex = 16
    start_scan = 0x0
    result_list = []

    if not file_exist(poison_file):
        return result_list
    with open(poison_file, "r") as fd:
        for line in fd.readlines():
            pattern = re.compile(r'\b0x[0-9a-fA-F]+\b')
            str_addr = line.strip()
            ret = pattern.findall(str_addr)
            if ret is None:
                continue
            int_addr = int(str_addr, int_to_hex) / pagesize
            int_list.append(int_addr)
    # 如果文件没索引到地址，则直接返回
    if not int_list:
        return result_list
    # 排序并且去重
    sort_list = sorted(list(set(int_list)))

    if sort_list[0] > start_scan:
        result_list.append([start_scan * pagesize,
                            sort_list[0] * pagesize - 1])
    # 遍历已经排序好的地址范围，然后将其划分区域
    for i in range(0, len(sort_list) - 1):
        # 已经按照页对齐，所以这里为相邻页时，进行区间合并
        if sort_list[i] + 1 == sort_list[i + 1]:
            continue
        else:
            if start_scan == sort_list[i + 1]:
                continue
            elif sort_list[i] < start_scan < sort_list[i + 1]:
                temp = [start_scan * pagesize,
                        sort_list[i + 1] * pagesize - 1]
            else:
                left = sort_list[i] * pagesize + 1
                right = (sort_list[i + 1] * pagesize) + pagesize - 1
                temp = [left, right]
        result_list.append(temp)
    # 将列表最后元素，添加进结果列表中
    result_list.append(
        [int((sort_list[-1]) * pagesize) + pagesize + 1, float('inf')])
    return result_list


def addr_write_cmd(path, addr, content):
    """
    传入要写的地址路径内容，然后执行写入操作
    :param path:
    :param addr:
    :param content:
    :return:
    """
    hex_to_int = 16
    page_size = cfg.PAGE_SIZE
    e_addr = hex(int(addr, hex_to_int) + page_size)
    write_cmd = ["%s/memmap" % (path), "/dev/kkmmap",
                 addr, e_addr, "write", content]
    process_execute(write_cmd)


def write_test(cur_location, ro_path):
    """
    传入文件指针以及路径，找出文件地址后，准备写入
    :param cur_location:
    :param ro_path:
    :return:
    """
    page_size = cfg.PAGE_SIZE
    hex_to_int = 16
    conf_dict = cfg.get_mem_conf()
    if not conf_dict:
        raise ValueError("config init failed！")

    content_list = cfg.WRITE_CONTENT.split()
    ce_addr_list = []
    poison_addr_file = cfg.POISON_ADDR
    if not file_exist(poison_addr_file):
        return
    with open(poison_addr_file, "r") as fd:
        fd.seek(cur_location)
        for line in fd.readlines():
            ce_addr_list.append(line.strip())
    for ce_addr in ce_addr_list:
        # 算出地址所在的页，并找对对应页的起始地址
        temp_addr = hex((int("%s" % (ce_addr), hex_to_int) /
                         page_size) * page_size)
        for content in content_list:
            addr_write_cmd(ro_path, temp_addr, content)


def modprob_dram(root_path, module_name):
    """
    检查模块是否加载以及没有加载时，进行加载
    :param root_path:
    :return:
    """
    # 查看扫描模块是否已经加载
    lsm_dram = ["lsmod"]
    std_out = shell_execute(lsm_dram)
    # 如果返回值是None，则表明没有加载，执行加载程序
    if std_out is not None:
        notin = False
        for mod in std_out.split("\n"):
            if not mod:
                continue
            if module_name == mod.split()[0]:
                notin = True
                break
        if not notin:
            # 加载扫描模块
            ins_dram = ["insmod", "%s/%s.ko" % (root_path, module_name)]
            # 加载模块失败，直接退出
            if process_execute(ins_dram) == -1:
                raise OSError("%s failed" % (ins_dram))
        else:
            logger.info("%s.ko has been insmod" % (module_name))
    else:
        logger.error("lsmod %s return null" % (module_name))


def modify_panic_param(handle_type):
    """
    对系统参数进行修改主要是UE的宕机参数
    :return:
    """
    content = ""
    conf_dict = cfg.get_mem_conf()
    if not conf_dict:
        raise ValueError("config init failed！")
    # 检查要修改配置的文件是否存在
    if not file_exist(cfg.HCI_PANIC):
        return
    if handle_type == "nopanic":
        # 对hci内核panic参数关闭，对UE错误不恐慌
        content = "0"
    elif handle_type == "panic":
        # 对hci内核panic参数打开，对UE错误恐慌
        content = "1"
    with open(cfg.HCI_PANIC, 'w') as fd:
        fd.write(content)


def get_page_size():
    """
    通过调用c写好的程序，不输入任何参数时，默认返回内存页大小，并传给全局变量
    :return:
    """
    try:
        cfg.PAGE_SIZE = os.sysconf('SC_PAGE_SIZE')
    except OSError as error:
        logger.error(error)
        raise error
    logger.info("pagesize is %s" % (cfg.PAGE_SIZE))


def get_file_location():
    """
    用来记录扫描开始前的文件指针
    :return: cur_location文件指针数值
    """
    conf_dict = cfg.get_mem_conf()
    if not conf_dict:
        raise ValueError("config init failed！")

    poison_addr_file = cfg.POISON_ADDR
    if not file_exist(poison_addr_file):
        return
    with open(poison_addr_file, "r") as fd:
        fd.readlines()
        cur_location = fd.tell()
    return cur_location


def start_staprun():
    # 查看staprun是否已经存在
    lsm_dram = ["pidof", "/usr/libexec/systemtap/stapio"]
    std_out = shell_execute(lsm_dram)
    if std_out is None:
        start_staprun_cmd = ["/usr/bin/staprun",
                             "-D",
                             "-o",
                             "/sf/log/today/sf_eccmem_stap_hook.log",
                             "/sf/modules/hci_mem_failure_stap_hook.ko"]
        # 执行失败，直接退出
        if process_execute(start_staprun_cmd) == -1:
            raise OSError("%s failed please check "
                          "hci_mem_failure_stap_hook.ko "
                          "has been insmod" % (start_staprun_cmd))
    else:
        logger.info("%s is running" % (lsm_dram))


def child_funcs(run_cmd):
    """
    子进程函数的构造，用于在主进程中执行
    :param run_cmd:
    :return:
    """
    logger.info("excute %s start", run_cmd)
    scan_read_write_choose(run_cmd)
    cfg.PROCESS_QUEUE.put(True)


def readmem(run_cmd_list):
    start = time.time()

    signal.signal(signal.SIGUSR1, fa_signal_handler)
    if not run_cmd_list:
        logger.error("run_cmd_list is %s" % (run_cmd_list))
    else:
        # 根据进程数申请进程池
        # 遍历cmd推进执行函数中
        for run_cmd in run_cmd_list:
            # 循环执行子进程
            child_funcs(run_cmd)
        # 如果主进程被siguser1，则继续执行
        reset_process_param()
        end = time.time()
        # 用于以几时几分几秒格式计算输出
        minuate, second = divmod(end - start, 60)
        hour, minuate = divmod(minuate, 60)
        logger.info("start : %s end : %s total time : %s --%02dh:%02dm:%02ds"
                 % (start, end, str(end - start), hour, minuate, second))


def mem_scan(args_dict, mem_region_list):
    """
    内存扫描函数的主入口，循环执行扫描程序
    :param args_dict:
    :param mem_region_list:
    :return:
    """
    conf_dict = cfg.get_mem_conf()
    if not conf_dict:
        raise ValueError("config init failed！")
    # 更新全局变量内存页大小
    get_page_size()
    # 用于控制是否修改宕机参数,默认为False
    panic_param = cfg.PANIC_PARAM
    # 配置文件设置为修改宕机参数才进行修改
    if panic_param == "True":
        modify_panic_param("nopanic")
    # 模块等文件的所在目录
    root_path = cfg.ROOT_PATH
    # 检测及运行staprun脚本
    #start_staprun()
    # 加载kkmmap模块
    modprob_dram(root_path, "kkmmap")
    # 表明开启的进程数
    p_num = int(args_dict['p_num'])
    # 取到扫描开始前的文件指针，用来写入操作，写入只针对新增的地址进行写入操作
    orign_location = get_file_location()
    # 阈值由配置文件输入，单位为G，需要将其转换成位
    threshold = int(float(conf_dict["threshold"]) * (2 ** 30))
    # 将地址分开存成地址范围汇总在scan_region_list中
    orig_region_list = addr_split(mem_region_list)
    # 从文件取出没有隔离的地址范围
    nopoison_addr_list = sort_addr(cfg.POISON_ADDR, cfg.PAGE_SIZE)
    # 用来存放可以扫描的区域
    scan_region_list = []
    if nopoison_addr_list:
        # 将已经隔离的地址区域从扫描区域中去除
        for orig_region in orig_region_list:
            scan_region_list += split_no_poison(
                orig_region[0], orig_region[1], nopoison_addr_list)
    else:
        scan_region_list = int_to_hex(orig_region_list)
    logger.info("scan_region_list : %s" % (scan_region_list))
    # 扫描程序的文件路径
    scan_path = "%s/memmap" % (root_path)
    # 对每一个区域根据阈值划分，返回拼接好的要执行的cmd列表
    run_cmd_list = split_region(scan_region_list,
                                threshold, scan_path, "kkmmap")
    # 通过多进程执行命令
    logger.info("run_cmd_list : %s" % (run_cmd_list))
    # 执行多进程扫描
    # todo
    process_scan(run_cmd_list, p_num)
    # readmem(run_cmd_list)
    # 将多出的poison_addr文件的新增错误进行扫描写入，看是否为UE
    # 判断是否写的开关
    if cfg.WRITE_TEST == "True":
        # 对ce地址进行写测试
        write_test(orign_location, root_path)
    # 配置文件设置为修改宕机参数才进行修改
    if panic_param == "True":
        # 关闭参数
        modify_panic_param("close")
