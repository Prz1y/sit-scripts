# -*-coding:utf-8 -*-

from utils import *


def check_e2fsprogs_installed(config):
    if not config.get('offline') and yum_install("e2fsprogs"):
        return True
    else:
        e2fsprogs_build_dir = offline_install('e2fsprogs', config)
        os.chdir(e2fsprogs_build_dir)
        cmd_list = [
            "sudo ./configure",
            "sudo make",
            "sudo make install"
        ]
        make_status = True
        for i in cmd_list:
            if not run_command(i):
                make_status = False
                break
        # 如果第一编译失败， 考虑换第二个安装包
        if not make_status:
            current_dir = os.path.dirname(os.path.abspath(__file__))
            tar_bank = os.path.realpath(os.path.join(current_dir, '../tools/e2fsprogs/kp/kp-e2fsprogs-1.43.5.tar.gz'))
            e2fsprogs_build_dir = offline_install_with_tarball(tar_bank)
            os.chdir(e2fsprogs_build_dir)
            make_status = True
            for i in cmd_list:
                if not run_command(i):
                    make_status = False
                    break
            if not make_status:
                res = run_command_with_output("sudo mkfs.ext4 --help")
                if "command not found" in res:
                    print("Error: Failed to build e2fsprogs from source.")
                    return False
    print("e2fsprogs installed successfully from source.")
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    return True


def check_smartmontools_installed(config):
    if has_install('smartctl', "6.5"):
        return True
    if not config.get('offline') and yum_install("smartmontools"):
        return True
    else:
        smartmontools_build_dir = offline_install('smartmontools', config)
        os.chdir(smartmontools_build_dir)

        if not run_command("sudo ./configure"):
            return False

        if not run_command("sudo make"):
            return False

        if not run_command("sudo make install"):
            return False

    print("smartmontools installed successfully from source.")
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    return True


def check_gunplot_installed(config):
    if not config.get('offline') and yum_install("gunplot"):
        return True
    else:
        gunplot_build_dir = offline_install('gunplot', config)
        os.chdir(gunplot_build_dir)

        if not run_command("sudo ./configure"):
            return False

        if not run_command("sudo make"):
            return False

        if not run_command("sudo make install"):
            return False

    print("gunplot installed successfully from source.")
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    return True


def check_libaio_installed(config):
    if not config.get('offline') and yum_install("libaio"):
        return True
    else:
        libaio_build_dir = offline_install('libaio_source_dir', config)
        os.chdir(libaio_build_dir)
        if not run_command("sudo sed -i '/install.*libaio.a/s/^/#/' src/Makefile"):
            return False

        if not run_command("sudo make"):
            return False

        if not run_command("sudo make install"):
            return False

    print("libaio installed successfully from source.")
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    return True


def check_fio_installed(config):
    if not config.get('offline') and yum_install("fio"):
        return True
    else:
        fio_build_dir = offline_install('fio_source_dir', config)
        os.chdir(fio_build_dir)
        if "fio-3_34" in fio_build_dir:
            cmd_list = [
                "sudo ./configure",
                'sudo make CFLAGS="-O2 -fno-tree-vectorize"',
                "sudo make install"
            ]
        else:
            cmd_list = [
                "sudo ./configure",
                'sudo make',
                "sudo make install"
            ]
        make_status = True
        for i in cmd_list:
            if not run_command(i):
                make_status = False
                break
        # 如果第一编译失败， 考虑换第二个安装包
        if not make_status:
            current_dir = os.path.dirname(os.path.abspath(__file__))
            tar_bank = os.path.realpath(os.path.join(current_dir, '../tools/fio/kp/kp-fio-fio-3.0.tar.gz'))
            fio_build_dir = offline_install_with_tarball(tar_bank)
            os.chdir(fio_build_dir)
            make_status = True
            for i in cmd_list:
                if not run_command(i):
                    make_status = False
                    break
            if not make_status:
                print("Error: Failed to build FIO from source.")
                return False
    print("FIO installed successfully from source.")
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    return True


def check_install(config):
    if run_command("g++ --version | grep g++ | grep {}".format(config["g++version"])):
        print("G++ installed successfully from rpm.")
        os.chdir(os.path.dirname(os.path.abspath(__file__)))
        return True


def check_gcc_installed(config):
    if not config.get('offline') and yum_install("g++"):
        return True
    if 'g++_source_dir' not in config:
        print('not config g++_source_dir continue')
        return True
    if run_command("g++ --version | grep g++ | grep {}".format(config["g++version"])):
        print('g++ already installed')
        return True
    path = config.get("g++_source_dir")
    os.chdir(path)

    # 安装顺序不能乱，有依赖
    rpm_list = [
        "cpp-10.2.1-3.8.al8.x86_64.rpm",
        "libgcc-10.2.1-3.8.al8.x86_64.rpm",
        "libgomp-10.2.1-3.8.al8.x86_64.rpm",
        "gcc-10.2.1-3.8.al8.x86_64.rpm",
        "libstdc++-10.2.1-3.8.al8.x86_64.rpm",
        "libstdc++-devel-10.2.1-3.8.al8.x86_64.rpm",
        "gcc-c++-10.2.1-3.8.al8.x86_64.rpm",
        "libquadmath-10.2.1-3.8.al8.x86_64.rpm",  # 这后面的三个rpm安装输出结果不一样，不能直接常规检测
        "libquadmath-devel-10.2.1-3.8.al8.x86_64.rpm",
        "libgfortran-10.2.1-3.8.al8.x86_64.rpm",
    ]
    print("Attempting to install {} using rpm...".format(rpm_list))
    for i in rpm_list:
        status, out, out_err = run_cmd("rpm -Uvh {}".format(i))
        print(out)
        print(out_err)
    if check_install(config):
        return True

    # 统一安装，系统自己解决依赖
    status, out, out_err = run_cmd("rpm -Uvh {}".format('./*'))
    print(out)
    print(out_err)
    if check_install(config):
        return True

    print("[{}] Error: Failed to install G++ from rpm.".format(status))
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    return False


# TODO 补充white list
def check_kernel_version(config):
    kernel_version_whitelist = [

    ]
    kernel_version = get_kernel_version()
    if kernel_version in kernel_version_whitelist:
        print("Kernel version {} is in the whitelist. Check passed.".format(kernel_version))
        return True
    print("Kernel version {} is NOT in the whitelist. Check failed.".format(kernel_version))
    return False


def check_cpu_cores(config):
    try:
        cores = int(subprocess.check_output("grep -c ^processor /proc/cpuinfo", shell=True).strip())
        if cores >= config.get('cpu-core'):
            print("CPU cores check passed: {} >= {}".format(cores, config.get('cpu-core')))
            return True
        else:
            print("CPU cores check failed: {} < {}".format(cores, config.get('cpu-core')))
            return False
    except Exception as e:
        print("Failed to get the number of CPU cores:", e)
        return False


def check_memory_size(config):
    mem_bytes = int(subprocess.check_output(['grep', 'MemTotal', '/proc/meminfo']).decode().split()[1]) * 1024
    mem_gb = mem_bytes / (1024 ** 3)
    if mem_gb >= config.get('mem'):
        print("Memory size check passed: {} GB >= {} GB".format(mem_gb, config.get('mem')))
        return True
    else:
        print("Memory size check failed: {} GB < {} GB".format(mem_gb, config.get('mem')))
    return False


def check_has_compare_baseline(config, device):
    """
    根据配置文件 中的baseline_dir（存放基准的文件夹）
    和磁盘 型号 检查对比基准线文件是否存在，最终路径根据cpu厂商和磁盘总容量组合
    :param config:
    :param device: 磁盘地址 :/dev/nvme0n1
    :return:
    """

    vendor = get_cpu_vendor()
    capacity = get_nvme_ssd_capacity(device)

    if not vendor or not capacity:
        print("Error:Unknown baseline path, Because failed to get cpu vendor or nvme ssd capacity")
        return False
    baseline_type = "{}_{}".format(vendor, capacity)
    baseline_path = os.path.join(config.get('baseline_dir'), baseline_type, config.get("type"))
    if not os.path.isdir(baseline_path):
        print("Error:baseline path '{}' is not exists ".format(baseline_path))
        return False
    if len(os.listdir(baseline_path)) < 1:
        print("Error: baseline path '{}' is empty".format(baseline_path))
        return False
    print("Baseline path check passed, dir path: {}".format(baseline_path))
    return baseline_path


def test_check_fio_installed():
    conf = {
        "offline": True,
        "g++_source_dir": "../tools/g++",
        "fio_source_dir": "../tools/fio-3_34",
        "g++version": "10.2.1",
    }
    check_gcc_installed(conf)
    # check_fio_installed(conf)


if __name__ == "__main__":
    test_check_fio_installed()
