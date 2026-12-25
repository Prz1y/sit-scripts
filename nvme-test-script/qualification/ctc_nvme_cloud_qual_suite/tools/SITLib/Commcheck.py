from datetime import datetime
import re
import os
import shutil
from SITLib.Messages import write_log
from SITLib.utils import execute_cmd, get_split_by_LF, get_config
import subprocess
import json
import time

def get_raid_num():
    num_list = []
    cmd = ''' storcli show ctrlcount|grep "Controller Count"|awk -F"=" {{'print $NF'}}'''
    num = execute_cmd(cmd)[1]
    num = int(num.strip())
    if num == 0:
        return num_list
    for i in range(num):
        num_list.append(i)
    return num_list


def get_smart_cmd(config_hdd):
    """ 
    return get smartctl info cmd
    """
    ret_cmd_list = []
    controller_num = get_raid_num()
    for controller in controller_num:
        if len(ret_cmd_list) != 0:
            break
        vd_all = execute_cmd(''' storcli /c{}/vall show | sed -n '/DG\/VD/,/VD=/p' | awk '$1 ~ /^[0-9]+\/[0-9]+$/ {{print $1}}' | awk -F '/' '{{print $2}}' '''.format(controller))[1]
        vd_all_list = get_split_by_LF(vd_all)
        eid_sid_list = []
        for vd in vd_all_list:
            cmd = ''' storcli  /c{}/v{} show all |grep -i "OS Drive Name" |awk {{'print $NF'}} '''.format(controller, vd)
            hdd_drives = execute_cmd(cmd)[1].strip()
            if config_hdd in hdd_drives:
                cmd = '''storcli /c{}/v{} show all| sed -n '/EID:Slt DID State DG/,/EID=Enclosure Device ID/p' | sed -n '/^[0-9]/p'| awk '{{print $2}}' '''.format(controller, vd)
                did_all = execute_cmd(cmd)[1]
                did_list = get_split_by_LF(did_all)
                for did in did_list:
                    ret_cmd = f''' smartctl -s on -i -d megaraid,{did} {config_hdd} '''
                    ret_cmd_list.append(ret_cmd)
                break
    
    if len(ret_cmd_list) == 0:
        ret_cmd = f''' smartctl -a {config_hdd} '''
        ret_cmd_list.append(ret_cmd)
            
    return ret_cmd_list

    

def get_disk_smart(hdd, log, record_flag = True):

    hdd = hdd.strip()

    if "dev" not in hdd:
        hdd = f"/dev/{hdd}"

    if "nvme" in hdd:
        cmd = f'''nvme smart-log {hdd}'''
        ret = execute_cmd(cmd)[1]
        if record_flag:
            msg = f'''================{hdd} smart info ================'''
            write_log(msg, log)
            write_log(ret, log)
            write_log("\n", log)
    else:
        smart_cmd_list = get_smart_cmd(hdd)
        for cmd in smart_cmd_list:
            ret = execute_cmd(cmd)[1]
            if record_flag:
                msg = f'''================{hdd} smart info ================'''
                write_log(msg, log)
                write_log(ret, log)
                write_log("\n", log)
    return ret

def collect_black_log(log_dir, bmcip=get_config("User","bmcip"), bmcname=get_config("User","bmcname"), bmcpwd=get_config("User","bmcpwd")):

    login_info = subprocess.getoutput('''curl -k -H "Content-Type: application/json" -X POST https://{}/''' \
                                              '''login -d '{{"username" :"{}","password" :"{}"}}' ''' \
                                              '''-c cookie 2>/dev/null'''.format(bmcip, bmcname, bmcpwd))
    if login_info.find("error") != -1:
        time.sleep(2)
        login_info = subprocess.getoutput('''curl -k -H "Content-Type: application/json" -X POST https://{}''' \
                                            '''/login -d '{{"username" :"{}","password" :"{}"}}' -c''' \
                                            ''' cookie 2>/dev/null '''.format(bmcip, bmcname, bmcpwd))
    token = json.loads(login_info)["token"]
    # download black box
    print("download black box log")
    # black_file = log_dir + "/bmcblackinfo.tar.gz"
    black_file = log_dir 
    black_box_cmd = '''curl -X POST -H "X-Auth-Token:{}" -H 'Content-Type: application/json' -d '{{"data":''' \
                    '''[]}}' https://{}/com/oembmc/control/log/dump/entry/action/CreateDump -b ./cookie -k''' \
                    ''' 2>/dev/null'''.format(token, bmcip)
    print(black_box_cmd)
    result = subprocess.getstatusoutput(black_box_cmd)
    if "ok" not in json.loads(result[1]).get("status"):
        black_box_cmd = '''curl -X POST -H "X-Auth-Token:{}" -H 'Content-Type: application/json' -d '{{"data":''' \
                    '''[]}}' https://{}/com/oembmc/control/log/dump/entry/action/CreateDump -b ./cookie -k''' \
                    ''' 2>/dev/null'''.format(token, bmcip)
        result = subprocess.getstatusoutput(black_box_cmd)
    if result[0] == 0:
        data_flag = eval(str(result[1]))['data']
    else:
        print("get dump data fail")
    # time.sleep(300)
    while True:
        cmd =   '''curl -X POST -H "X-Auth-Token:{}" -H 'Content-Type: application/json' -d '{{"data":''' \
                '''[]}}' https://{}/com/oembmc/control/log/dump/entry/action/GetProcessValue -b ./cookie -k''' \
                ''' 2>/dev/null'''.format(token, bmcip)
        # print(cmd)
        result = subprocess.getstatusoutput(cmd)
        process_value = json.loads(result[1]).get("data")
        process_value = int(process_value)
        # print(process_value)
        if 100 == process_value:
            break
        time.sleep(1) 
    down_cmd = '''curl -X GET -H "X-Auth-Token:{}" -H 'Content-Type: application/json' -b ./cookie -k ''' \
                ''' https://{}/download/dump/{} > {}'''.format(token, bmcip, data_flag, black_file)
    print(down_cmd)
    subprocess.getoutput(down_cmd)
    # log out
    delete_cmd = '''curl -k -H "X-Auth-Token:{}" -H "Content-Type: application/json" -X POST''' \
                    ''' https://{}/logout -b cookie 2>/dev/null'''.format(token, bmcip)
    subprocess.getoutput(delete_cmd)

def get_system_hdd():
    """
    获取系统硬盘
    :return:
    """
    ret_hdd = ""
    return_result = execute_cmd('''lsblk | grep '/boot' | sed -n '1p' ''')[1].split(" ")[0].strip()
    if return_result.find("sd") != -1:
        ret_hdd =  re.findall("(sd.*)[0-9]", return_result)[0]
    elif return_result.find("nvme") != -1:
        ret_hdd =  re.findall("(nvme.*n.).*", return_result)[0]
    ret_hdd = f"/dev/{ret_hdd}"
    return ret_hdd


def get_all_hdd():
    """
    获取所有硬盘
    :return:
    """
    hdd = execute_cmd('''iostat -x 1 1 | sed -n '7,$p' | awk {'print $1'} | grep -v '^dm' ''')[1]
    list_hdd = get_split_by_LF(hdd)
    return list_hdd

def get_all_nvme():
    hdd = execute_cmd(''' nvme list |grep "/dev" |awk '{{print $1}}' ''')[1]
    list_hdd = get_split_by_LF(hdd)
    return list_hdd

def get_now_time():
    return datetime.now().strftime('%Y-%m-%d %H:%M:%S')

def iostat_record(log, run_time=""):
    """
    后台记录iostat
    :param file:
    :return:
    """
    execute_cmd('''iostat -xmt 1 {} >> {} '''.format(run_time, log))

def power_off_nvme(hdd):

    try:
        hdd = hdd.split("/")[-1]
        pcie_info = execute_cmd(f''' ls -l /sys/block |grep {hdd} ''')[1]
        pcie_bdf = pcie_info.split("/")[-4].split(".")[0]
        slotID_info = execute_cmd(f''' grep -r "{pcie_bdf}" /sys/bus/pci/slots ''')[1]
        slotID = slotID_info.split("/")[-2]
        cmd = f''' echo 0 > /sys/bus/pci/slots/{slotID}/power '''
        execute_cmd(cmd)
        return slotID
    except Exception as e:
        print(e)
        return ""

def power_on_nvme(hdd,slotID):
    try:
        # hdd = hdd.split("/")[-1]
        # pcie_info = execute_cmd(f''' ls -l /sys/block |grep {hdd} ''')[1]
        # pcie_bdf = pcie_info.split("/")[-4].split(".")[0]
        # slotID_info = execute_cmd(f''' grep -r "{pcie_bdf}" /sys/bus/pci/slots ''')[1]
        # slotID = slotID_info.split("/")[-2]
        cmd = f''' echo 1 > /sys/bus/pci/slots/{slotID}/power '''
        execute_cmd(cmd)
        return ""
    except Exception as e:
        print(e)
        return f"power on {hdd} fail!"

def is_fio_installed():
    """
    检查FIO是否安装
    :return:
    """
    return_code = execute_cmd("fio --help")[0]
    if return_code == 0:
        return True
    else:
        return False

def is_iostat_installed():
    return_code = execute_cmd("iostat -V")[0]
    if return_code == 0:
        return True
    else:
        return False

def is_ipmitool_installed():

    return_code = execute_cmd("ipmitool -V")[0]
    if return_code == 0:
        return True
    else:
        return False

def is_umtool_installed():
    return_code = execute_cmd("umtool -v")[0]
    if return_code == 0:
        return True
    else:
        return False

def get_hdd_bdf(hdd):
    try:
        hdd = hdd.split("/")[-1]
        pcie_info = execute_cmd(f''' ls -l /sys/block |grep {hdd} ''')[1]
        pcie_bdf = pcie_info.split("/")[-4].replace("0000:","")
        return pcie_bdf
    except Exception as e:
        print(e)
        return ""

def get_hdd_speed(hdd, log, record_flag = True):
    bdf = get_hdd_bdf(hdd)
    cmd = f''' lspci -s {bdf} -vvv|grep "LnkCap:" '''
    ret = execute_cmd(cmd)[1]
    cmd2 = f''' lspci -s {bdf} -vvv|grep "LnkSta:" '''
    ret2 = execute_cmd(cmd2)[1]
    if record_flag:
        msg = f'''================{hdd} speed info================'''
        write_log(msg, log)
        write_log(ret, log)
        write_log("\n", log)
        write_log(ret2, log)
        write_log("\n", log)
    return [ret,ret2]

def clear_log():
    if os.path.isfile("/var/log/messages"):
        execute_cmd("cat /dev/null > /var/log/messages")
    elif os.path.isfile("/var/log/syslog"):
        execute_cmd("cat /dev/null > /var/log/syslog")
    if os.path.isfile("/var/log/dmesg"):
        execute_cmd("cat /dev/null > /var/log/dmesg")
    if os.path.isfile("/var/log/mcelog"):
        execute_cmd("cat /dev/null > /var/log/mcelog")
    execute_cmd("dmesg -c")
    execute_cmd("ipmitool sel clear")

def collect_log(log_path):
    """
    收集日志
    :return:
    """
    messages_out = os.path.join(log_path, "messages.log")
    if os.path.isfile("/var/log/messages"):
        execute_cmd('''cat /var/log/messages >> {}'''.format(messages_out))
    elif os.path.isfile("/var/log/syslog"):
        execute_cmd('''cat /var/log/syslog >> {}'''.format(messages_out))
    elif shutil.which("journalctl"):
        execute_cmd('''journalctl -b --no-pager >> {}'''.format(messages_out))
    execute_cmd('''dmesg >> {}'''.format(os.path.join(log_path,"dmesg.log")))
    execute_cmd('''ipmitool sel elist >> {}'''.format(os.path.join(log_path,"sel.log")))
    if os.path.isfile("/var/log/mcelog"):
        execute_cmd('''cat /var/log/mcelog >> {}'''.format(os.path.join(log_path,"mce.log")))


def remove_nvme_right(s):
    match = re.match(r'(/dev/nvme\d)', s)
    if match:
        return match.group(1)
    return ""








