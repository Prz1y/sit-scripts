#!/usr/bin/env bash
#Version: 1.0
#Author: zhoushikang@baidu.com
#History: 

opt=$1

Cur_Dir=$(cd "$(dirname "$0")"; pwd)
osVersion=$(cat /etc/redhat-release)
kernelVersion=$(uname -a)
bmcVersion=""
biosVersion=""
nvme_tool="nvme"
smart_tool="smartctl"
lstopo_tool="lstopo-no-graphics"

#config_Dir_flag=$(ls | grep 'result')

if [[ ! -d ${Cur_Dir}/result ]]; then
    mkdir -p ${Cur_Dir}/result
fi

if [[ ! -d ${Cur_Dir}/result/log ]]; then
    mkdir -p ${Cur_Dir}/result/log
fi

mv ${Cur_Dir}/result/system_config ${Cur_Dir}/result/system_config_$(date +%Y%m%d-%H%M%S) >/dev/null 2>&1
service ipmi restart >/dev/null 2>&1

function hwconfig(){
    
    manufacturer=$(dmidecode -t system | awk -F: '/Manufacturer:/{print $2}' | sed 's/^[[:space:]]*//g')
    productName=$(dmidecode -t system | awk -F: '/Product Name:/{print $2}' | sed 's/^[[:space:]]*//g')
    baseboardVersion=$(dmidecode -t system | grep 'Version:' |sed 's/^[[:space:]]*//g')
    baseboardSN=$(dmidecode -t system | awk -F: '/Serial Number:/{print $2}' | sed 's/^[[:space:]]*//g')
    echo "Manufacturer:	$manufacturer" >> ${Cur_Dir}/result/system_config
    echo "Product Name:	$productName" >> ${Cur_Dir}/result/system_config
    echo "Baseboard:	$baseboardVersion SN: $baseboardSN" >> ${Cur_Dir}/result/system_config
    
    echo "Hostname:	$(hostname)" >> ${Cur_Dir}/result/system_config
    cpu_Info=$(dmidecode -t processor | awk -F : '/Version:/{print $2}'| sed -n 1p | sed 's/^[[:space:]]*//g')
    cpu_Num=$(dmidecode -t processor | awk -F : '/Version:/{print $2}'| wc -l)
    echo "Processors:	${cpu_Info} x ${cpu_Num}" >> ${Cur_Dir}/result/system_config
    mem_list=$(dmidecode -t memory | grep -vi 'no dimm\|Array'| awk -F: '/Part Number:/{print $2}' | sed 's/^[[:space:]]*//g' | sed 's/\s*$//g')
    mem_configure_speed=$(dmidecode -t memory | grep "Configured Clock" | grep -v "Unknown" | awk -F ":" '{print $NF}' | awk -F " " '{print $1}' | uniq | sed 's/^[[:space:]]*//g' | sed 's/\s*$//g')
    mem_speed=$(dmidecode -t memory | grep "Speed:" | grep -v "Configured\|Unknown" | awk -F ":" '{print $NF}' | awk -F " " '{print $1}' | uniq | sed 's/^[[:space:]]*//g' | sed 's/\s*$//g')
    mem_size=$(dmidecode -t memory | grep Size | grep -v "No Module" | uniq | awk -F: '{print $2}' | sed 's/^[[:space:]]*//g' | sed 's/\s*$//g')
  
    echo "${mem_list}" > ${Cur_Dir}/result/log/mem_list
    echo "${mem_size}" > ${Cur_Dir}/result/log/mem_size

    cat ${Cur_Dir}/result/log/mem_list | sort -u > ${Cur_Dir}/result/log/mem_type
    cat ${Cur_Dir}/result/log/mem_size | sort -u > ${Cur_Dir}/result/log/size_type

    num=1
    cat ${Cur_Dir}/result/log/mem_type | while read line
    do
        mem_size=$(cat ${Cur_Dir}/result/log/mem_size | sed -n ${num}p)
        mem_num=$(cat ${Cur_Dir}/result/log/mem_list | grep "${line}" | wc -l)
        echo "Memory${num}: ${line},${mem_size},Speed:${mem_speed},Configured Clock Speed:${mem_configure_speed} x ${mem_num}" >> ${Cur_Dir}/result/system_config
        let num=num+1
    done

 #   mem_num=$(cat ${Cur_Dir}/data/mem_list | wc -l)

    if [[ "${mem_size}" =~ "GB" ]]; then
        mem_size=$(dmidecode -t memory | grep Size | grep -v "No Module" | uniq | awk -F: '{print $2}' | awk -F " " '{print $1}' | sed 's/^[[:space:]]*//g' | sed 's/\s*$//g')
    elif [[ "${mem_size}" =~ "MB" ]]; then
        mem_size=$(dmidecode -t memory | grep Size | grep -v "No Module" | uniq | awk -F: '{print $2}' | awk -F " " '{print $1}' | sed 's/^[[:space:]]*//g' | sed 's/\s*$//g')
        mem_size=$(echo ${mem_size} 1024 | awk '{printf("%.0f", $1/$2)}') 
    fi

#    for i in ${mem_list}
#    do
#        mem_info=$i
#        mem_count=$(dmidecode -t memory | grep -vi 'no dimm'| grep "$i"| awk -F: '/Part Number:/{print $2}' | wc -l)
#        echo "Memory:		${mem_size} x ${mem_count} ${mem_info} ${mem_speed} ${mem_configure_speed}" >> ${Cur_Dir}/result/system_config
#        #let j+=1
#    done
    nvme_list=$(ls /sys/class/nvme)
    n=1
    for i in ${nvme_list}
    do
        model_name=$(cat /sys/class/nvme/${i}/model)
        serial_num=$(cat /sys/class/nvme/${i}/serial)
        firmware_version=$(cat /sys/class/nvme/${i}/firmware_rev)
        node_info=$(cat /sys/class/nvme/${i}/device/numa_node)
        nvme_cur_speed=$(cat /sys/class/nvme/${i}/device/current_link_speed)
        nvme_cur_width=$(cat /sys/class/nvme/${i}/device/current_link_width)
        echo "NVMe$n:   ${i},${model_name},${serial_num},FW:${firmware_version},node${node_info},${nvme_cur_speed},${nvme_cur_width}" >> ${Cur_Dir}/result/system_config
        let n+=1
    done
    disk_list=$(lsscsi | awk '/dev/{print $NF}')
    d=1
    for i in ${disk_list}
    do
        device_model=$(${smart_tool} -i $i | awk -F: '/Device Model/{print $2}' | sed 's/^[[:space:]]*//g')
        serial_num=$(${smart_tool} -i $i | awk -F: '/Serial Number/{print $2}' | sed 's/^[[:space:]]*//g')
        firmware_version=$(${smart_tool} -i $i | awk -F: '/Firmware Version/{print $2}' | sed 's/^[[:space:]]*//g')
        echo "disk$d:   $i,${device_model},${serial_num},FW:${firmware_version}" >> ${Cur_Dir}/result/system_config
        let d+=1
    done
    net_list=$(lspci -nn | grep 'Ethernet' | sed 's/^[[:space:]]*//g')
    if [[ ! -z ${net_list} ]]; then
        echo "Network:
$net_list" >> ${Cur_Dir}/result/system_config
    else
        echo "Network:	None" >> ${Cur_Dir}/result/system_config
    fi
    raid_list=$(lspci -nn | grep RAID)
    if [[ ! -z ${raid_list} ]]; then
        echo "RAID Adapter:	
$raid_list" >> ${Cur_Dir}/result/system_config
    else
        echo "RAID Adapter:	None" >> ${Cur_Dir}/result/system_config
    fi
    hba_list=$(lspci -nn | grep SCSI)
    if [[ ! -z ${hba_list} ]]; then
        echo "HBA Adapter:
$hba_list" >> ${Cur_Dir}/result/system_config
    else
        echo "HBA Adapter:	None" >> ${Cur_Dir}/result/system_config
    fi
    echo "OS Version:	${osVersion}" >> ${Cur_Dir}/result/system_config
    echo "Kernel Version:	${kernelVersion}" >> ${Cur_Dir}/result/system_config
    echo "Hostname:	$(hostname)" >> ${Cur_Dir}/result/system_config
    os_ip=$(ip add | grep -v "127.0.0.1" | awk '/inet /{$1="";print}' | sed 's/^[[:space:]]*//g')
    echo "OS IP:		$os_ip" >> ${Cur_Dir}/result/system_config
    biosVersion=$(dmidecode -t bios | awk -F : '/Version:/{print $2}' | sed 's/^[[:space:]]*//g')
    biosDate=$(dmidecode -t bios | grep 'Release Date' | sed 's/^[[:space:]]*//g')
    biosVendor=$(dmidecode -t bios | awk -F: '/Vendor/{print $2}' | sed 's/^[[:space:]]*//g')
    echo "BIOS Version:	${biosVersion} ${biosDate} $biosVendor" >> ${Cur_Dir}/result/system_config
    bmcVersion=$(ipmitool mc info | awk -F: '/Firmware Revision/{print $2}' | sed 's/^[[:space:]]*//g')
    ip_lan1=$(ipmitool lan print 1 | grep "IP Address  " | awk -F: '{print $2}' | sed 's/^[[:space:]]*//g')
    ip_lan8=$(ipmitool lan print 8 | grep "IP Address  " | awk -F: '{print $2}' | sed 's/^[[:space:]]*//g')
    echo "BMC Version:	$bmcVersion" >> ${Cur_Dir}/result/system_config
    echo "BMC IP:		$ip_lan1" >> ${Cur_Dir}/result/system_config
    echo "BMC share IP:		$ip_lan8" >> ${Cur_Dir}/result/system_config
    
    cat ${Cur_Dir}/result/system_config

}

function swconfig(){

    echo "not defined."

} 


if [[ $opt == "-a" || $opt == "" ]]; then
    hwconfig
    ${Cur_Dir}/tools/${lstopo_tool} > ${Cur_Dir}/result/system_lstopo.txt
    lspci -tv -i ${Cur_Dir}/tools/pci.ids > ${Cur_Dir}/result/system_lspci.txt
elif [[ $opt == "" ]]; then
    echo "empty"
fi