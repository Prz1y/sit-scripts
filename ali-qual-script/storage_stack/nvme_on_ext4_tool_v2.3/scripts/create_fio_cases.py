# -*-coding:utf-8 -*-
from copy import deepcopy

from nvme_ssd import *
from utils import load_config, NoSpaceRawConfigParser


# 获取待测试的ssd name 选择一个盘进行测试
def get_test_ssd():
    nvme_device = get_nvme_info()
    if len(nvme_device) >= 1:
        nvme_device = nvme_device[0]
        print("NVMe SSD count is more than 1, test will choose the first one: {}".format(nvme_device['name']))
    return nvme_device


# TODO 增加服务化的case生成逻辑
# def create_fio_test_case(test_type):
#     # 定义基础路径
#     base_dir = os.path.dirname(os.path.abspath(__file__))
#     tests_dir = os.path.join(base_dir, '../tests')
#     # 确定目标子目录
#     if test_type == "performance":
#         sub_dir = 'performance'
#         run_time = 15 * 60  # 15 minutes in seconds
#         performance_cases = [
#             ("randwrite", [1], [1], [4, 128, 512]),
#             ("randread", [1], [1], [4, 128, 512]),
#             ("randwrite", [4, 8], [8], [4, 128, 512]),
#             ("randread", [4, 8], [8], [4, 128, 512]),
#             ("randrw", [1], [4], [16], [10, 50, 90])
#         ]
#     elif test_type == "stability":
#         sub_dir = 'stability'
#         stability_cases = [
#             ("randwrite", 1, 16, 16, "12h"),
#             ("randread", 1, 16, 16, "12h"),
#             ("randrw", 1, 16, 16, "6d", 30)
#         ]
#     else:
#         raise ValueError("Invalid test type specified. Use 'performance' or 'stability'")
#
#     # 创建目标目录
#     target_dir = os.path.join(tests_dir, sub_dir)
#     if not os.path.exists(target_dir):
#         os.makedirs(target_dir)
#
#     # 生成Perf case
#     if test_type == "performance":
#         nvme_devices = get_nvme_info()
#         if (len(nvme_devices) > 1):
#             print("NVMe SSD count is more than 1, test will choose the first one: {}".format(nvme_devices[0]['name']))
#         nvme_ssd_name = nvme_devices[0]['name']
#         nvme_ssd_size = convert_capacity_to_gb(nvme_devices[0]['size'])
#         nvme_ssd_device = '/dev/{}'.format(nvme_devices[0]['name'])
#         nvme_ssd_mount = '/mnt/{}'.format(nvme_devices[0]['name'])
#         format_ssd_to_ext4(nvme_ssd_device, nvme_ssd_mount)
#
#         case_number = 1
#         for case in performance_cases:
#             op_type, numjobs_list, iodepth_list, iosizes = case[:4]
#             rwratios = case[4] if len(case) == 5 else None
#
#             for numjobs in numjobs_list:
#                 for iodepth in iodepth_list:
#                     for iosize in iosizes:
#                         if rwratios:
#                             for rwratio in rwratios:
#                                 case_name = "{:02d}_{}_{}x{}_{}k_{}".format(case_number, op_type, numjobs, iodepth,
#                                                                             iosize, rwratio)
#                                 file_name = "{}.fio".format(case_name)
#                                 file_path = os.path.join(target_dir, file_name)
#                                 with open(file_path, 'w') as f:
#                                     f.write("[global]\n")
#                                     f.write("ioengine=libaio\n")
#                                     f.write("direct=1\n")
#                                     f.write("rw={}\n".format(op_type))
#                                     f.write("bs={}k\n".format(iosize))
#                                     f.write("size={}G\n".format(nvme_ssd_size))
#                                     f.write("iodepth={}\n".format(iodepth))
#                                     f.write("time_based=1\n")
#                                     f.write("runtime={}\n".format(run_time))
#                                     f.write("group_reporting=1\n")
#                                     f.write("rwmixread={}\n".format(rwratio))
#                                     # f.write("write_lat_log={}\n".format(case_name))
#                                     # f.write("write_iops_log={}\n".format(case_name))
#                                     f.write("\n")
#                                     f.write("[{}]\n".format(case_name))
#                                     f.write("filename=/mnt/{}/test\n".format(nvme_ssd_name))
#                                     f.write("numjobs={}\n".format(numjobs))
#                                 case_number += 1
#                         else:
#                             case_name = "{:02d}_{}_{}x{}_{}k".format(case_number, op_type, numjobs, iodepth, iosize)
#                             file_name = "{}.fio".format(case_name)
#                             file_path = os.path.join(target_dir, file_name)
#                             with open(file_path, 'w') as f:
#                                 f.write("[global]\n")
#                                 f.write("ioengine=libaio\n")
#                                 f.write("direct=1\n")
#                                 f.write("rw={}\n".format(op_type))
#                                 f.write("bs={}k\n".format(iosize))
#                                 f.write("size={}G\n".format(nvme_ssd_size))
#                                 f.write("iodepth={}\n".format(iodepth))
#                                 f.write("time_based=1\n")
#                                 f.write("runtime={}\n".format(run_time))
#                                 f.write("group_reporting=1\n")
#                                 # f.write("write_lat_log={}\n".format(case_name))
#                                 # f.write("write_iops_log={}\n".format(case_name))
#                                 f.write("\n")
#                                 f.write("[{}]\n".format(case_name))
#                                 f.write("filename=/mnt/{}/test\n".format(nvme_ssd_name))
#                                 f.write("numjobs={}\n".format(numjobs))
#                             case_number += 1
#
#     # 生成稳定性测试 case
#     elif test_type == "stability":
#         nvme_devices = get_nvme_info()
#         if (len(nvme_devices) > 1):
#             print("NVMe SSD count is more than 1, test will choose the first one: {}".format(nvme_devices[0]['name']))
#         nvme_ssd_name = nvme_devices[0]['name']
#         nvme_ssd_size = convert_capacity_to_gb(nvme_devices[0]['size'])
#         nvme_ssd_device = '/dev/{}'.format(nvme_devices[0]['name'])
#         nvme_ssd_mount = '/mnt/{}'.format(nvme_devices[0]['name'])
#         format_ssd_to_ext4(nvme_ssd_device, nvme_ssd_mount)
#
#         case_number = 1
#         log_msec = [6000, 6000, 60000]  # 日志采集精度分别为 6s 6s 1min
#         for case in stability_cases:
#             op_type, numjobs, iodepth, iosize, run_time = case[:5]
#             rwratio_params = case[5:] if len(case) > 5 else None
#             case_name = "{:02d}_{}_{}x{}_{}k".format(case_number, op_type, numjobs, iodepth, iosize)
#             file_name = "{}.fio".format(case_name)
#             file_path = os.path.join(target_dir, file_name)
#             with open(file_path, 'w') as f:
#                 f.write("[global]\n")
#                 f.write("ioengine=libaio\n")
#                 f.write("direct=1\n")
#                 f.write("rw={}\n".format(op_type))
#                 f.write("bs={}k\n".format(iosize))
#                 f.write("size={}G\n".format(nvme_ssd_size))
#                 f.write("iodepth={}\n".format(iodepth))
#                 f.write("time_based=1\n")
#                 f.write("runtime={}\n".format(run_time))
#                 f.write("group_reporting=1\n")
#                 if op_type == "randrw" and rwratio_params:
#                     f.write("rwmixread={}\n".format(rwratio_params[0]))
#                 f.write("log_avg_msec={}\n".format(log_msec[case_number - 1]))  # 控制日志采集频率
#                 f.write("write_lat_log={}\n".format(case_name))
#                 f.write("write_iops_log={}\n".format(case_name))
#                 f.write("\n")
#                 f.write("[{}]\n".format(case_name))
#                 # f.write("filename=/dev/nvme0n1\n")
#                 f.write("filename=/mnt/{}/test\n".format(nvme_ssd_name))
#                 f.write("numjobs={}\n".format(numjobs))
#             case_number += 1


class FioCase():
    base_dir = os.path.dirname(os.path.abspath(__file__))
    tests_dir = os.path.join(base_dir, '../tests')
    case_path = "./case_config.json"

    def __init__(self, config, is_need_format_ssd=True, **kwargs):
        self.config = config
        self.type = config.get('type')
        self.is_need_format_ssd = is_need_format_ssd
        self.nvme_info = get_test_ssd()
        if not self.nvme_info:
            print("No SSD found, please check [lsblk -d -o NAME,SIZE,TYPE]")
            sys.exit(1)
        self.case_all = load_config(self.case_path)

    def _init_file_dir(self, case_type):
        target_dir = os.path.join(self.tests_dir, case_type)
        if not os.path.exists(target_dir):
            os.makedirs(target_dir)

    @staticmethod
    def write_fio(file_path, fio_config):
        with open(file_path, 'w') as configfile:
            fio_config.write(configfile)

    def _set_performance_item(self, op_type="", iosize="", iodepth="", run_time="", rwratio="", numjobs="",
                              case_name="", **kwargs):

        config = NoSpaceRawConfigParser()
        config.add_section("global")
        config.set("global", "ioengine", "libaio")
        config.set("global", "direct", "1")
        config.set("global", "rw", op_type)
        config.set("global", "bs", "{}k".format(iosize))
        config.set("global", "size", "{}G".format(convert_capacity_to_gb(self.nvme_info['size'])))
        config.set("global", "iodepth", iodepth)
        config.set("global", "time_based", "1")
        config.set("global", "runtime", run_time)
        config.set("global", "group_reporting", "1")
        if rwratio:
            config.set("global", "rwmixread", rwratio)
        config.add_section(case_name)
        config.set(case_name, "filename", "/mnt/{}/test".format(self.nvme_info['name']))
        config.set(case_name, "numjobs", numjobs)
        return config

    def _set_performance_case(self, case_type):
        item_dict = self.case_all.get("performance")
        run_time = 15 * 60  # 15 minutes in seconds
        case_number = 1
        for case in item_dict:
            op_type, numjobs_list, iodepth_list, iosizes = case[:4]
            rwratios = case[4] if len(case) == 5 else None
            for numjobs in numjobs_list:
                for iodepth in iodepth_list:
                    for iosize in iosizes:
                        if rwratios:
                            for rwratio in rwratios:
                                case_name = "{:02d}_{}_{}x{}_{}k_{}".format(case_number, op_type, numjobs,
                                                                            iodepth,
                                                                            iosize, rwratio)
                                config = self._set_performance_item(op_type=op_type, iosize=iosize, iodepth=iodepth,
                                                                    run_time=str(run_time), rwratio=rwratio,
                                                                    numjobs=numjobs, case_name=case_name)

                                file_path = os.path.join(self.tests_dir, case_type, "{}.fio".format(case_name))
                                self.write_fio(file_path, config)
                                case_number += 1
                        else:
                            case_name = "{:02d}_{}_{}x{}_{}k".format(case_number, op_type, numjobs, iodepth, iosize)
                            config = self._set_performance_item(op_type=op_type, iosize=iosize, iodepth=iodepth,
                                                                run_time=str(run_time), rwratio="", numjobs=numjobs,
                                                                case_name=case_name)
                            file_path = os.path.join(self.tests_dir, case_type, "{}.fio".format(case_name))
                            self.write_fio(file_path, config)
                            case_number += 1

    def _set_stability_item(self, op_type="", iosize="", iodepth="", run_time="", rwratio_params=None, numjobs="",
                            case_name="", log_msec=None, **kwargs):
        config = NoSpaceRawConfigParser()
        config.add_section("global")
        config.set("global", "ioengine", "libaio")
        config.set("global", "direct", "1")
        config.set("global", "rw", op_type)
        config.set("global", "bs", "{}k".format(iosize))
        config.set("global", "size", "{}G".format(convert_capacity_to_gb(self.nvme_info['size'])))
        config.set("global", "iodepth", iodepth)
        config.set("global", "time_based", "1")
        config.set("global", "runtime", run_time)
        config.set("global", "group_reporting", "1")
        if op_type == "randrw" and rwratio_params:
            config.set("global", "rwmixread", rwratio_params[0])
        config.set("global", "log_avg_msec", log_msec[kwargs["case_number"] - 1])
        config.set("global", "write_lat_log", case_name)
        config.set("global", "write_iops_log", case_name)
        config.add_section(case_name)
        config.set(case_name, "filename", "/mnt/{}/test".format(self.nvme_info['name']))
        config.set(case_name, "numjobs", numjobs)

        return config

    def _set_stability_case(self, case_type):
        item_dict = self.case_all.get("stability")
        case_number = 1
        log_msec = [6000, 6000, 60000]  # 日志采集精度分别为 6s 6s 1min
        for case in item_dict:
            op_type, numjobs, iodepth, iosize, run_time = case[:5]
            rwratio_params = case[5:] if len(case) > 5 else None
            case_name = "{:02d}_{}_{}x{}_{}k".format(case_number, op_type, numjobs, iodepth, iosize)
            file_path = os.path.join(self.tests_dir, case_type, "{}.fio".format(case_name))
            config = self._set_stability_item(op_type=op_type, iosize=iosize, iodepth=iodepth, run_time=str(run_time),
                                              rwratio_params=rwratio_params, numjobs=numjobs, case_name=case_name,
                                              log_msec=log_msec, case_number=case_number)
            self.write_fio(file_path, config)
            case_number += 1

    def _set_warm_up_item(self, item_dict):
        config = NoSpaceRawConfigParser()
        for section in item_dict.get("job_name", []):
            config.add_section(section)
            for key, value in item_dict[section].items():
                config.set(section, key, value)
        return config

    def _set_swam_up_case(self):
        item_dict = deepcopy(self.case_all.get("warm_up"))
        item_dict["global"]["size"] = "{}G".format(convert_capacity_to_gb(self.nvme_info['size']))
        item_dict["seq_write"]["filename"] = "/mnt/{}/test".format(self.nvme_info['name'])
        item_dict["random_write"]["filename"] = "/mnt/{}/test".format(self.nvme_info['name'])
        config = self._set_warm_up_item(item_dict)
        file_path = os.path.join(self.tests_dir, "warm_up", "warm_up.fio")
        self.write_fio(file_path, config)

    def create_case(self, case_type):
        if case_type == "performance":
            self._set_performance_case(case_type)
        elif case_type == "stability":
            self._set_stability_case(case_type)
        elif case_type == "warm_up":
            self._set_swam_up_case()
        else:
            raise ValueError("Invalid test type specified. Use 'performance' or 'stability' or swam_up")

    def fio_case_main(self):
        if self.is_need_format_ssd:
            nvme_ssd_device = '/dev/{}'.format(self.nvme_info['name'])
            nvme_ssd_mount = '/mnt/{}'.format(self.nvme_info['name'])
            format_ssd_to_ext4(nvme_ssd_device, nvme_ssd_mount)

        self._init_file_dir("warm_up")
        self.create_case("warm_up")
        self._init_file_dir(self.type)
        self.create_case(self.type)
