# -*-coding:utf-8 -*-
import time

from create_fio_cases import *
from parse_result import *
from pre_check import *
from utils import *

reload(sys)
sys.setdefaultencoding("utf-8")


class TestBase(object):
    def __init__(self, config):
        self.config = config
        self.type = config.get('type', 'performance')
        self.device = get_test_ssd()
        if self.device:
            self.device = '/dev/{}'.format(self.device['name'])
        self.baseline_path = get_base_line_path(config, self.type)

        print('Test type: {}, test ssd: {}'.format(self.type, self.device))
        # 稳定性测试不需要baseline
        if self.baseline_path:
            print("Baseline dir: {}".format(self.baseline_path))
        if not self.device:
            print("No SSD found, please check [lsblk -d -o NAME,SIZE,TYPE]")
            sys.exit(1)

    def run_fio_tests(self):
        if not self.config.get('run', False):
            return
        if not os.path.exists(self.config.get('result_dir')):
            os.makedirs(self.config.get('result_dir'))
        base_dir = os.path.dirname(os.path.abspath(__file__))
        test_dir = os.path.join(base_dir, self.config.get(self.type))
        # 收集所有需要执行的测试文件
        test_files = [os.path.join(root, file)
                      for root, _, files in os.walk(test_dir)
                      for file in files if file.endswith(".fio")]

        total_tests = len(test_files)
        test_files.sort()
        if total_tests == 0:
            print("No FIO test cases found in the specified directory.")
            return
        print("Found {} FIO test cases.".format(total_tests))
        print_centered_message_with_border('TEST START')

        start_time = time.time()
        for i, file_path in enumerate(test_files):
            print("Running FIO test {}/{}: {}".format(i + 1, total_tests, file_path))
            if not run_command(
                    "sudo fio --output-format=json --output={}/{}.json {}".format(self.config.get('result_dir'), i + 1,
                                                                                  file_path)):
                print("Run case: {} fail".format(file_path))
                sys.exit(1)

            elapsed_time = time.time() - start_time
            avg_time_per_test = elapsed_time / (i + 1)
            remaining_tests = total_tests - (i + 1)
            remaining_time = remaining_tests * avg_time_per_test
            elapsed_time_str = time.strftime("%H:%M:%S", time.gmtime(elapsed_time))
            remaining_time_str = time.strftime("%H:%M:%S", time.gmtime(remaining_time))
            current_time_str = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime())
            progress = float(i + 1) / total_tests
            progress_bar = "#" * int(progress * 50)
            progress_bar = progress_bar.ljust(50)
            print(
                "[{}] {:.2%} complete  | Elapsed: {} | Remaining: {} | Current Time: {}".format(progress_bar, progress,
                                                                                                elapsed_time_str,
                                                                                                remaining_time_str,
                                                                                                current_time_str))
        print("All FIO tests completed.")

        print_centered_message_with_border('TEST PASS')

    def pre_check(self, func):
        print_centered_message_with_border('ENV CHECK BEGIN')
        if self.config.get('debug-mode'):
            return True
        for f in func:
            if not f(self.config):
                return False
        print_centered_message_with_border('ENV CHECK SUCCESS')
        # 如果使用默认的baseline,不检查baseline 配置
        # if not self.config.get('use_default_baseline', False):
        #     print_centered_message_with_border('CONFIG CHECK BEGIN')
        #     res = check_has_compare_baseline(self.config, self.device)
        #     if not res:
        #         return False
        #     self.baseline_path = res
        #     print_centered_message_with_border('CONFIG CHECK SUCCESS')
        return True

    def generate(self):
        if not self.config.get('generate', False):
            return
        print("Generate {} cases".format(self.type))
        fio_case_obj = FioCase(self.config)
        fio_case_obj.fio_case_main()

    def ssd_warm_up(self):
        if not self.config.get('warm_up_ssd', False):
            print("Skip running SSD warm up task")
            return
        warm_up_task = self.config.get('warm_up_task', '')  # 存储SSD预热的文件路径
        if not os.path.exists(warm_up_task):
            warm_up_task = os.path.join(FioCase.tests_dir, "warm_up", "warm_up.fio")
        print_centered_message_with_border('WARM UP START')
        print "Warm up task case path: {}".format(warm_up_task)
        out_path = os.path.join(os.path.dirname(self.config.get('result_dir')), "warm_up")
        if not os.path.exists(out_path):
            os.makedirs(out_path)
        if not run_command("sudo fio --output-format=json --output={}/warm_up.json {}".format(out_path, warm_up_task)):
            print('Fail to execute warmup task')
            return
        print("Execute SSD warm up task successfully")

    def parse_result(self):
        results = parse_all_fio_results(self.config.get('result_dir'))

        # 执行baseline比较的逻辑
        if self.config.get('exec_cmp'):
            baseline = parse_all_fio_results(self.baseline_path)
            compare_fio_results(results, baseline)

        save_to_csv(results, self.config.get('output_csv_file'))
        print("Results have been saved to {}".format(self.config.get('output_csv_file')))

    # 将所有结果汇总 tar czvf result.tar.gz env_summary tsar_io fio_results.csv ../tests/performance/*
    def collect_all_results(self):
        run_command(
            'sudo tar czvf result.tar.gz env_summary tsar_io fio_results.csv *.log *.svg ../results/{}/*'.format(
                self.type))
        return

    # 执行性能测试


class RunPerformance(TestBase):
    def __init__(self, config):
        super(RunPerformance, self).__init__(config)

    def run_fio_tests(self):
        super(RunPerformance, self).run_fio_tests()
        get_envinfo(self.device)
        get_tsar_io_data('5', '360')  # 以时间间隔5展示过去6小时的数据

    def pre_check(self):
        func = [
            check_cpu_cores,
            check_memory_size,
            check_gcc_installed,
            check_libaio_installed,
            check_fio_installed,
            check_smartmontools_installed,
            check_e2fsprogs_installed,
        ]
        return super(RunPerformance, self).pre_check(func)


# 执行稳定性测试
class RunStability(TestBase):
    def __init__(self, config):
        super(RunStability, self).__init__(config)

    def run_fio_tests(self):

        smart_log_before = run_nvme_smart_log(self.device)
        # 执行测试
        super(RunStability, self).run_fio_tests()
        # 获取测试后的 SMART 日志
        smart_log_after = run_nvme_smart_log(self.device)

        # 获取相关数据
        before_data_units_written = parse_smart_log(smart_log_before, 'data_units_written')
        after_data_units_written = parse_smart_log(smart_log_after, 'data_units_written')

        before_host_write_commands = parse_smart_log(smart_log_before, 'host_write_commands')
        after_host_write_commands = parse_smart_log(smart_log_after, 'host_write_commands')

        if before_data_units_written is None or after_data_units_written is None or before_host_write_commands is None or after_host_write_commands is None:
            print("Error: Could not find necessary SMART attributes.")

        # 计算差值
        delta_data_units_written = after_data_units_written - before_data_units_written
        delta_host_write_commands = after_host_write_commands - before_host_write_commands

        if delta_host_write_commands == 0:
            print("Error: Host write commands did not change.")

        data_unit_size_in_bytes = 512

        # 计算WAF
        waf = (delta_data_units_written * data_unit_size_in_bytes) / (delta_host_write_commands * 4 * 1024)
        print("Caulate WAF = {}".format(waf))

        res_log_files = rename_files_in_directory()
        gen_svg(self.device)  # 生成结果svg图像，用于后续观察实验结果
        gen_svg_from_file(res_log_files)  # 生成结果svg图像，用于后续观察实验结果
        get_tsar_io_data('5', '10080')  # 五分钟的时间间隔，采集过去168小时/7天的数据

    def pre_check(self):
        func = [
            check_cpu_cores,
            check_memory_size,
            check_gcc_installed,
            check_libaio_installed,
            check_fio_installed,
            check_gunplot_installed,
            check_smartmontools_installed,
            check_e2fsprogs_installed
        ]
        return super(RunStability, self).pre_check(func)


def main():
    # 获取必要命令行参数
    parser = argparse.ArgumentParser("sudo nohup python -u run_test.py --config config.json &")
    parser.add_argument('--config', type=str, help='Path to the configuration file')
    parser.add_argument('--c', action='store_true', help='Clean test files')
    parser.add_argument('-b', '--baseline_type', action='store', choices=['hygon', 'intel', 'kunpeng'], help='baseline type')
    args = parser.parse_args()

    if args.c:
        clean()
        sys.exit(0)

    if not args.config:
        print("Config file is needed to run this tool")
        sys.exit(1)

    config = load_config(args.config)

    check_args(args, config)

    config["baseline_type"] = args.baseline_type
    if config.get('type', "performance") == 'performance':
        performance_test = RunPerformance(config)
        if not performance_test.pre_check():
            sys.exit(1)
        if config.get('generate', False):
            performance_test.generate()
        if config.get('run', False):
            performance_test.ssd_warm_up()
            performance_test.run_fio_tests()
            performance_test.parse_result()
        return
    else:
        stability_test = RunStability(config)
        if not stability_test.pre_check():
            sys.exit(1)
        if config.get('generate', False):
            stability_test.generate()
        if config.get('run', False):
            stability_test.ssd_warm_up()
            stability_test.run_fio_tests()
            stability_test.parse_result()
        return


def check_args(args, config):
    if config.get('exec_cmp'):
        assert args.baseline_type, "command error, exec_cmp need [-b]"
        assert os.path.exists(config['baseline_dir']), 'baseline_dir error. {} not exist'.format(config['baseline_dir'])


def _test_():
    config = load_config("config_performance.json")
    config['baseline_type'] = "intel"
    RunPerformance(config).parse_result()
    sys.exit()


if __name__ == "__main__":
    # _test_()
    main()
