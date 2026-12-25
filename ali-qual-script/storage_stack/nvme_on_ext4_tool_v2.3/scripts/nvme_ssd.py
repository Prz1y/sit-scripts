# -*-coding:utf-8 -*-
import traceback
from utils import *


def delete_all_partitions_parted(device):
    print("Deleting all partitions on {} using parted...".format(device))
    try:
        # 获取设备的分区信息
        result = subprocess.check_output("sudo parted {} --script -- print".format(device), shell=True,
                                         stderr=subprocess.STDOUT)

        output = result.strip()
        lines = output.splitlines()

        # 确定分区号并删除分区
        for line in lines:
            if line.startswith(" "):
                parts = line.split()
                partition_number = parts[0]
                run_command("sudo parted {} --script -- rm {}".format(device, partition_number))

        print("All partitions on {} have been deleted.".format(device))
    except Exception as e:
        print("Failed to delete partitions on {}: {}".format(device, e))


# /dev/nvme0n1 /mnt/nvme0n1
def format_ssd_to_ext4(device, mount_point):
    try:
        print_centered_message_with_border("TEST DEVICE CHECK")

        delete_all_partitions_parted(device)

        # 卸载设备，确保没有挂载点
        run_command("sudo umount {}".format(device))

        # 创建 ext4 文件系统
        if not run_command("sudo mkfs.ext4 -F {}".format(device)):
            return

            # 创建并挂载文件系统
        if not run_command("sudo mkdir -p {}".format(mount_point)):
            return
        if not run_command("sudo mount {} {}".format(device, mount_point)):
            return

        print("{} 已成功格式化为 ext4 文件系统并挂载".format(device))

        print_centered_message_with_border("TEST DEVICE CHECK PASS")

    except subprocess.CalledProcessError as e:
        print("格式化过程中发生错误: {}".format(e))

    except Exception as e:
        print("其他错误: {}".format(e))


def get_real_size(disk):
    """获取磁盘可用空间"""
    try:
        #
        cmd = "df -BG -x tmpfs -x devtmpfs --output=source,avail,used | grep {}".format(disk['NAME'])
        result = subprocess.check_output(cmd, shell=True)
        result = result.decode('utf-8', 'ignore')  # Decode bytes to string，忽略解码错误
        if not result:
            return disk['SIZE']

        # Filesystem     Avail  Used
        # /dev/nvme0n1      0G 3482G
        avail, used = result.strip().split()[1:]
        avail, used = int(avail.strip('G')), int(used.strip('G'))
        return "{}G".format(avail + used)
    except subprocess.CalledProcessError:
        pass
    except:
        traceback.print_exc()
    return disk['SIZE']


def get_nvme_info():
    try:
        # 使用 lsblk 命令获取块设备信息
        result = subprocess.check_output("lsblk -d -o NAME,SIZE,TYPE", shell=True)
        result = result.decode('utf-8', 'ignore')  # Decode bytes to string，忽略解码错误

        # 解析输出
        lines = result.splitlines()
        headers = lines[0].strip().split()
        devices = []
        for line in lines[1:]:
            # 将每一行按空格进行分割，但保持第一个字段（NAME）的完整，以免分割错位
            parts = line.strip().split(None, len(headers) - 1)
            devices.append(dict(zip(headers, parts)))

        # 筛选 NVMe 设备
        nvme_devices = []
        for device in devices:
            if device['TYPE'] == 'disk' and device['NAME'].startswith('nvme'):
                # 获取实际容量 kunpeng 机器在格式化成ext4后实际可用容量会变小
                size = get_real_size(device)
                nvme_devices.append({
                    'name': device['NAME'],
                    'size': size,
                })

        if nvme_devices:
            print("Found NVMe SSD(s):")
            for nvme in nvme_devices:
                print("Device Name: /dev/{name}, Size: {size}".format(**nvme))
        else:
            print("No NVMe SSDs found.")

        return nvme_devices

    except subprocess.CalledProcessError as e:
        traceback.print_exc()
        print("Failed to get NVMe SSD information:", e)
        return []


if __name__ == "__main__":
    get_nvme_info()