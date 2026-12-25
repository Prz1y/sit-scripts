# -*-coding:utf-8 -*-

import ConfigParser
import commands
import json
import os
import re
import subprocess
import sys


def clean():
    base_dir = os.path.dirname(os.path.abspath(__file__))
    results_dir = os.path.join(base_dir, '../results')
    tests_dir = os.path.join(base_dir, '../tests')

    # 删除 results 目录下的所有文件和目录
    if os.path.exists(results_dir):
        run_command('sudo rm -rf {}'.format(os.path.join(results_dir, '*')))

    # 删除 tests 目录下的所有文件和目录
    if os.path.exists(tests_dir):
        run_command('sudo rm -rf {}'.format(os.path.join(tests_dir, '*')))

    run_command('sudo rm -rf {}'.format('nohup.out'))

    print("Results and tests directories have been cleaned.")


# 加载配置文件
def load_config(file_path):
    with open(file_path, 'r') as f:
        config = json.load(f)
    return config


# 终端命令执行
def run_command(command):
    try:
        subprocess.check_call(command, shell=True)
        return True
    except Exception as e:
        print("Command failed with error: {}".format(e))
        return False


def run_command_with_output(command):
    try:
        result = commands.getoutput(command)
        return result
    except Exception as e:
        print("Command failed with error: {}".format(e))
        return ""


def compare_versions(version1, version2):
    """
    比较两个版本号。

    :param version1: 第一个版本号，字符串形式
    :param version2: 第二个版本号，字符串形式
    :return: v1 >= v2
    """

    def format_string_to_int(string):
        try:
            return int(string)
        except Exception:
            return 0

    # 将版本号按点号分隔成列表
    v1_parts = list(map(format_string_to_int, version1.split('.')))
    v2_parts = list(map(format_string_to_int, version2.split('.')))

    # 使两个列表长度相同，较短的列表用0填充
    max_length = max(len(v1_parts), len(v2_parts))
    v1_parts.extend([0] * (max_length - len(v1_parts)))
    v2_parts.extend([0] * (max_length - len(v2_parts)))
    for v1, v2 in zip(v1_parts, v2_parts):
        if v1 < v2:
            return False
        elif v1 > v2:
            return True
    return True


def has_install(package_name, target_version, version_cmd=None):
    """
    是否安装指定版本的工具
    :param package_name: 工具包名字
    :param target_version: 要安装的版本号
    :param version_cmd: 获取版本号的指令 默认 sudo {package_name} --version
    :return:
    """
    if not version_cmd:
        version_cmd = 'sudo {} --version'.format(package_name)
    if run_command(version_cmd):
        try:
            version_current = run_command_with_output(version_cmd).split("\n")[0]
            version_current = re.search(r'(\b\d+(?:\.\d*[a-zA-Z0-9]*)*\b)', version_current).group(1)
            if compare_versions(version_current, str(target_version)):
                return True
        except Exception as e:
            pass
    return False


# 有网络环境中，先尝试yum进行安装
def yum_install(package):
    print("Attempting to install {} using yum...".format(package))
    if run_command("yum install -y {}".format(package)):
        print("{} installed successfully using yum.".format(package))
        return True
    else:
        print(" installation using yum failed, trying offline installation...")
    return False


# 离线环境安装
def offline_install(source_dir, config):
    tarball = [f for f in os.listdir(config.get(source_dir)) if f.endswith('.tar.gz')]
    if not tarball:
        print("No tar.gz file found in the specified directory.")
        return False

    tarball_path = os.path.join(config.get(source_dir), tarball[0])
    if not run_command("tar -xzf {} -C {}".format(tarball_path, config.get(source_dir))):
        return False

    # Change directory to the extracted source directory
    fio_extracted_dir = tarball_path.replace('.tar.gz', '')
    fio_build_dir = os.path.join(fio_extracted_dir)
    return fio_build_dir


def offline_install_with_tarball(tarball_name):
    if not os.path.exists(tarball_name):
        print ("No [%s] file found in the specified directory." % tarball_name)
        return False
    tarball_path = os.path.dirname(tarball_name)

    if not run_command("tar -xzf {} -C {}".format(tarball_name, tarball_path)):
        return False
    fio_extracted_dir = tarball_name.replace('.tar.gz', '')
    fio_build_dir = os.path.join(fio_extracted_dir)
    return fio_build_dir


def run_cmd(cmd):
    proc = subprocess.Popen(
        cmd,
        shell=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE
    )
    stdout_data, stderr_data = proc.communicate()
    return proc.returncode, stdout_data.decode('utf-8'), stderr_data.decode('utf-8')


def rpm_install(package):
    if isinstance(package, list):
        package = ' '.join(package)

    print("Attempting to install {} using rpm...".format(package))
    status, out, out_err = run_cmd("rpm -Uvh {}".format(package))
    print(out)
    print(out_err)
    if status == 0:
        return True
    else:
        # 已安装检测
        package_names = list(map(lambda x: x.split('.rpm')[0], package.split()))
        # 已安装检测逻辑
        all_already_installed = True
        for name in package_names:
            if "package {} is already installed".format(name) not in out_err and u"软件包 {} 已经安装".format(name) not in out_err:
                all_already_installed = False
                break

        if all_already_installed:
            print("All packages were already installed.")
            return True

        return False


def get_kernel_version():
    try:
        result = subprocess.Popen(['uname', '-r'], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        stdout, stderr = result.communicate()

        if result.returncode != 0:
            return "Error: {}".format(stderr)
        else:
            return stdout.strip()
    except Exception as e:
        return "Error: {}".format(str(e))


def get_ssd_info(nvme_ssd):
    ssd_info = ""
    try:
        if has_install('smartctl', "6.5"):
            tool_path = "smartctl"
        else:
            tool_path = '../tools/smartmontools/smartmontools-6.5/smartctl'
        result = subprocess.Popen(['sudo', tool_path, '--info', '{}'.format(nvme_ssd)], stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE)
        stdout, stderr = result.communicate()
        if result.returncode != 0:
            ssd_info = "Error: {}, ssd: {}".format(stderr, nvme_ssd)
        else:
            ssd_info = stdout
    except Exception as e:
        ssd_info = "Error: {}".format(str(e))
    return ssd_info.strip()


def get_cpu_info():
    cpu_info = ""
    try:
        result = subprocess.Popen(['sudo', 'lscpu'], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        stdout, stderr = result.communicate()
        if result.returncode != 0:
            cpu_info = "Error: {}".format(stderr)
        else:
            cpu_info = stdout
    except Exception as e:
        cpu_info = "Error: {}".format(str(e))
    return cpu_info.strip()


def get_cpu_vendor():
    """
    获取cpu厂商信息
    :return:
    """
    cpu_info = get_cpu_info()
    vendor2keys = {
        "hygon": ["hygon"],
        "intel": ["intel"],
        "kunpeng": ["kunpeng", "hisilicon"],
        "yitian": ["yitian"],
        "feiteng": ["s2500"],  # TODO feiteng代数更新后需要兼容
        "amd": ["amd"],
        "shenwei": ['sw']
    }

    model_str = re.search(r'Model name: *(.+)\n', cpu_info)
    model_str = model_str.group(1).lower() if model_str else ""
    vendor_str = re.search(r'Vendor: *(.+)\n', cpu_info)
    vendor_str = vendor_str.group(1).lower() if vendor_str else ""

    for vendor, keys in vendor2keys.items():
        for key in keys:
            if key in vendor_str or key in model_str:
                return vendor
    return ""


def get_nvme_ssd_capacity(device):
    try:
        nvme_ssd_info = str(get_ssd_info(device))
        capacity = re.search(r'Total NVM Capacity: .*\[(\d+\.\d+\s*[TGM]B)]\n', nvme_ssd_info).group(1)
        capacity, unit = capacity.split()
        if not capacity:
            return None
    except Exception as e:
        print("Error:Fail to get Total NVM Capacity  {}".format(str(e)))
        return None
    return capacity


def get_memory_info():
    memory_info = ""
    try:
        result = subprocess.Popen(['sudo', 'free', '-h'], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        stdout, stderr = result.communicate()
        if result.returncode != 0:
            memory_info = "Error: {}".format(stderr)
        else:
            memory_info = stdout
    except Exception as e:
        memory_info = "Error: {}".format(str(e))
    return memory_info.strip()


def get_envinfo(nvme_ssd):
    ssd_info = get_ssd_info(nvme_ssd)
    cpu_info = get_cpu_info()
    memory_info = get_memory_info()
    kernel_version = get_kernel_version()

    with open("env_summary", "w") as f:
        f.write("Kernel Version:\n")
        f.write(kernel_version + "\n\n")

        f.write("SSD Information:\n")
        f.write(ssd_info + "\n\n")

        f.write("CPU Information:\n")
        f.write(cpu_info + "\n\n")

        f.write("Memory Information:\n")
        f.write(memory_info + "\n")

    print("System information has been saved to 'env_summary' file.")


def run_nvme_smart_log(device):
    result = subprocess.Popen(['nvme', 'smart-log', device], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    stdout, stderr = result.communicate()
    if result.returncode != 0:
        return "Error: {}".format(stderr)
    return stdout


def parse_smart_log(log, key):
    for line in log.split('\n'):
        if key in line:
            # 去掉逗号分隔符，并将结果转换为整数
            return int(line.split(':')[1].strip().replace(',', ''))
    return None


def print_centered_message_with_border(message):
    border_length = 60
    print('+' + '-' * (border_length - 2) + '+')
    for line in message.split('\n'):
        total_padding = border_length - len(line)
        left_padding = total_padding // 2
        right_padding = total_padding - left_padding
        print('|' + ' ' * (left_padding - 1) + line + ' ' * (right_padding - 1) + '|')
    print('+' + '-' * (border_length - 2) + '+')


# 获取 tsar -io的展示数据 展示过去 minutes 小时的数据
def get_tsar_io_data(period, minutes, output_file='tsar_io'):
    try:
        result = subprocess.Popen(['tsar', '-io', '--watch', minutes, '--interval', period], stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE)
        stdout, stderr = result.communicate()

        if result.returncode != 0:
            tsar_io_data = "Error: {}".format(stderr)
        else:
            tsar_io_data = stdout

        with open(output_file, 'w') as file:
            file.write(tsar_io_data)
        print("The past {} tsar io data has been saved to {}".format(minutes, output_file))

    except Exception as e:
        error_message = "Error: {}".format(str(e))
        with open(output_file, 'w') as file:
            file.write(error_message)


# 将.log文件全部重新命名
def rename_files_in_directory():
    files = os.listdir('.')
    pattern = re.compile(r'(\.)(\d+)(\.log)$')

    new_filename_list = []
    for filename in files:
        if pattern.search(filename) and os.path.isfile(filename):
            # 使用正则表达式替换，将 .X 提取并放在 _clat 之前
            new_filename = pattern.sub(r'_\2_\1log', filename, 1)
            # 替换 _clat 在前面的定位符
            new_filename = re.sub(r'(_clat)(_)(.*)\.log$', r'\2\3_\1.log', new_filename)
            # 重命名
            os.rename(filename, new_filename)
            print("Renamed: {} -> {}".format(filename, new_filename))
            new_filename_list.append(new_filename)
    return new_filename_list


def gen_svg(nvme_ssd):
    run_command("sudo fio_generate_plots {}".format(nvme_ssd))

def gen_svg_from_file(files):
    for path in files:
        print('gender svg from {}'.format(path))
        run_command("sudo fio_generate_plots {}".format(path))
    print('gender svg end: {}'.format(' '.join(files)))


def convert_capacity_to_gb(size_str):
    match = re.match(r"([0-9.]+)([GMKTB])", size_str, re.I)
    if not match:
        raise ValueError("Invalid size format: {}".format(size_str))

    number, unit = match.groups()
    number = float(number)
    unit = unit.upper()

    # 转换为GB
    if unit == 'T':
        return int((number - 0.1) * 1024)
    elif unit == 'G':
        return int(number)
    elif unit == 'M':
        return number // 1024
    elif unit == 'K':
        return number // (1024 ** 2)
    elif unit == 'B':
        return number // (1024 ** 3)
    else:
        raise ValueError("Unrecognized unit: {}".format(unit))


class NoSpaceRawConfigParser(ConfigParser.RawConfigParser):

    def write(self, fp):
        """Write an .ini-format representation of the configuration state."""
        if self._defaults:
            fp.write("[%s]\n" % ConfigParser.DEFAULTSECT)
            for (key, value) in self._defaults.items():
                fp.write("%s=%s\n" % (key, str(value).replace('\n', '\n\t')))
            fp.write("\n")
        for section in self._sections:
            fp.write("[%s]\n" % section)
            for (key, value) in self._sections[section].items():
                if key == "__name__":
                    continue
                if (value is not None) or (self._optcre == self.OPTCRE):
                    key = "=".join((key, str(value).replace('\n', '\n\t')))
                fp.write("%s\n" % (key))
            fp.write("\n")


def get_base_line_path(config, type_):
    if not config.get('exec_cmp'):
        return None

    # 内核/机型/type
    path_dir = config.get("baseline_dir", '.')

    # 4.19.91-007.ali4000.alios7.x86_64
    # 5.10.134-007.ali5000.al8.x86_64
    kernel = get_kernel_version()
    # kernel = '4.19.91-007.ali4000.alios7.x86_64'

    kernel_code = re.search(r'(\d+\.\d+).', kernel)
    if not kernel_code:
        print("get kernel version failed!: {}".format(kernel))
        sys.exit(1)

    kernel_dir = 'kernel_' + kernel_code.group(1).replace('.', '')
    path = os.path.join(path_dir, kernel_dir, config['baseline_type'], type_)
    if not os.path.exists(path):
        print("baseline dir not found! {}".format(path))
        sys.exit(1)

    return path
