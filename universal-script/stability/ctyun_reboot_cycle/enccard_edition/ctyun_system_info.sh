#!/bin/bash

#===============================================================================
# Filename: ctyun_system_info.sh
# Author: xubt1@chinatelecom.cn
# Date: 2023/04/13 17:37:00
# Version: v1.0
#
# Description: Collect system information to match with system check script 
# 1. Collect overall hardware information for multiple components.
# 2. Display system information when running stress or power cycle test.
# 3. Match with system_check script to find any errors about system.
#===============================================================================

function white_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7;echo -ne "$_TEXT\t"   
}
function red_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7;echo -ne "\033[31m$_TEXT\033[0m\n" 	      
}
function blue_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7;echo -ne "\033[1;44;37m$_TEXT\033[0m\n"   
}
function green_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9;echo -ne "\033[32m$_TEXT\033[0m\n" 
}

# display system information
function show_system_info() {
    echo -e " ---------------- System Information ---------------- "
    os_title=(
        [0]="OS Version" \
        [1]="Kernel Version" \
        [2]="Product Serial" \
        [3]="Product Name" \
        [4]="Manufacturer"
    )
    os_value=(
        [0]=$(cat /etc/ctyunos-release) \
        [1]=$(uname -r) \
        [2]=$(echo $(dmidecode -t1 |grep "Serial Number" |awk -F':' '{print $2}')) \
        [3]=$(echo $(dmidecode -t1 |grep "Product Name" |awk -F':' '{print $2}')) \
        [4]=$(echo $(dmidecode -t1 |grep "Manufacturer" |awk -F':' '{print $2}'))
    )
    local index
    for ((index=0; index<${#os_title[@]}; index++));do
        if [[ -z ${os_value[$index]} ]]; then
            white_color ${os_title[$index]}
            red_color ":Null" 
        else
            white_color "${os_title[$index]}"
            green_color ":" "${os_value[$index]}"
        fi
    done
}

# display board information from SMBIOS by dmidecode type 2
function show_board_info() {
    echo -e " ---------------- Board Information ---------------- "
    board_title=(
        [0]="Board Manuf" \
        [1]="Board Product" \
        [2]="Board Version" \
        [3]="Board Serial"
    )
    board_value=(
        [0]=$(echo $(dmidecode -t2 |grep "Manufacturer" |awk -F':' '{print $2}')) \
        [1]=$(echo $(dmidecode -t2 |grep "Product Name" |awk -F':' '{print $2}')) \
        [2]=$(echo $(dmidecode -t2 |grep "Version" |awk -F':' '{print $2}')) \
        [3]=$(echo $(dmidecode -t2 |grep "Serial Number" |awk -F':' '{print $2}'))
    )
    local index
    for ((index=0; index<${#board_title[@]}; index++));do
        if [[ -z ${board_value[$index]} ]]; then
            white_color ${board_title[$index]}
            red_color ": Null" 
        else
            white_color "${board_title[$index]}"
            green_color ":" "${board_value[$index]}"
        fi
    done
}

# display bios information from SMBIOS by dmidecode type 1
function show_bios_info() {
    echo -e " ---------------- BIOS Information ---------------- "
    bios_title=(
        [0]="BIOS Vendor" \
        [1]="BIOS Version" \
        [2]="Release Date" \
        [3]="BIOS ROM Size" \
        [4]="BIOS Revision"
    )
    bios_value=(
        [0]=$(echo $(dmidecode -t0 |grep "Vendor" |awk -F':' '{print $2}')) \
        [1]=$(echo $(dmidecode -t0 |grep "Version" |awk -F':' '{print $2}')) \
        [2]=$(echo $(dmidecode -t0 |grep "Release Date" |awk -F':' '{print $2}')) \
        [3]=$(echo $(dmidecode -t0 |grep "ROM Size" |awk -F':' '{print $2}')) \
        [4]=$(echo $(dmidecode -t0 |grep "BIOS Revision" |awk -F':' '{print $2}')) 
    )
    local index
    for ((index=0; index<${#bios_title[@]}; index++));do
        if [[ -z ${bios_value[$index]} ]]; then
            white_color ${bios_title[$index]}
            red_color ": Null" 
        else
            white_color "${bios_title[$index]}"
            green_color ":" "${bios_value[$index]}"
        fi
    done
}

# display bmc information from BMC by ipmitool
function show_bmc_info() {
    echo -e " ---------------- BMC Information ---------------- "
    bmc_title=(
        [0]="Firmware Version" \
        [1]="BMC IP Address" \
        [2]="IP Address Source" \
        [3]="BMC MAC Address"
    )
    bmc_value=(
        [0]=$(echo $(ipmitool mc info |grep "Firmware Revision" |awk -F':' '{print $2}')) \
        [1]=$(echo $(ipmitool lan print 1 |grep "IP Address" |grep -v "Source" |awk -F':' '{print $2}')) \
        [2]=$(echo $(ipmitool lan print 1 |grep "IP Address Source" |awk -F':' '{print $2}')) \
        [3]=$(echo $(ipmitool lan print 1 | awk '/MAC Address/ {print $4}')) \
    )
    local index
    for ((index=0; index<${#bmc_title[@]}; index++));do
        if [[ -z ${bmc_value[$index]} ]]; then
            white_color ${bmc_title[$index]}
            red_color ": Null" 
        else
            white_color "${bmc_title[$index]}"
            green_color ":" "${bmc_value[$index]}"
        fi
    done
}

# display cpu information by dmidecode type 4 and lscpu
function show_cpu_info() {
    echo -e " ---------------- Processor Information ---------------- "
    cpu_title=(
        [0]='Socket Designation' \
        [1]='Version' \
        [2]='ID' \
        [3]='Microcode' \
        [4]='Voltage' \
        [5]='Current Speed' \
        [6]='Core Count' \
        [7]='Core Enabled' \
        [8]='Thread Count' 
    )
    cpu_value=(
        [0]='Socket Designation' \
        [1]='Socket Model Name' \
        [2]='Socket ID\t' \
        [3]='Microcode\t\t' \
        [4]='CPU Voltage' \
        [5]='Current Speed' \
        [6]='CPU Core Count' \
        [7]='Core Enabled' \
        [8]='Thread Count' 
    )
    # socket_total=$(lscpu | awk '/Socket\(s\)/ {print $2}')
    socket_total=$(dmidecode -t 4 |grep "Processor Information" |wc -l)
    local index1
    local index2
    for ((index1=0; index1<${#cpu_title[@]}; index1++));do 
        for ((index2=1; index2<=${socket_total}; index2++));do
            case $index1 in
            0 ) 
                socket[$index2]=$(dmidecode -t4 | grep "${cpu_title[$index1]}" \
                | head -"${index2}" | tail -1 | awk '{print $3,$4}')
                ;;
            1 ) 
                version[$index2]=$(dmidecode -t4 | grep "${cpu_title[$index1]}" \
                | head -"${index2}" | tail -1 | awk '{print $2,$3,$4,$5,$6,$7,$8}')
                ;;
            2 )
                cpuid[$index2]=$(dmidecode -t4 | grep "${cpu_title[$index1]}" \
                | head -"${index2}" | tail -1 | awk '{print $4,$3,$2}')
                ;;
            3 ) 
                microcode[$index2]=$(cat /proc/cpuinfo | grep -i "${cpu_title[$index1]}" \
                | awk '{print $3}')
                ;;
            4 ) 
                voltage[$index2]=$(dmidecode -t4 | grep "${cpu_title[$index1]}" \
                | head -"${index2}" | tail -1 | awk '{print $2,$3}')
                ;;
            5 ) 
                current_speed[$index2]=$(lscpu | awk '/CPU MHz/ {print $3}' \
                | head -"${index2}" | tail -1)
                ;;
            6 )
                core_count[$index2]=$(dmidecode -t4 | grep "${cpu_title[$index1]}" \
                | head -"${index2}" | tail -1 | awk '{print $3,$4}')
                ;;
            7 )
                core_enabled[$index2]=$(dmidecode -t4 | grep "${cpu_title[$index1]}" \
                | head -"${index2}" | tail -1 | awk '{print $3,$4}')
                ;;
            8 )
                thread_count[$index2]=$(lscpu | awk '/Thread\(s\) per core/ {print $4}' \
                | head -"${index2}" | tail -1)
                ;;

            esac
        done
    done

    local index3
    for ((index3=1; index3<=${socket_total}; index3++));do
        blue_color ${socket[$index3]}
        white_color ${cpu_value[1]};  green_color ":" $(echo ${version[$index3]})
        white_color ${cpu_value[2]}
        green_color ":" ${cpuid[$index3]:1:1}${cpuid[$index3]:3:2}${cpuid[$index3]:6:2}
        white_color "${cpu_value[3]}\c"
        green_color ":" ${microcode[$index3]:0:2}${microcode[$index3]:7:2}
        white_color ${cpu_value[4]};  green_color ":" ${voltage[$index3]}
        white_color ${cpu_value[5]};  green_color ":" ${current_speed[$index3]}" MHz"
        white_color ${cpu_value[6]}
        green_color ":" ${core_count[$index3]}"( Enabled:${core_enabled[$index3]})"
        thread_count[$index3]=$((thread_count[$index3]*core_enabled[$index3]))
        white_color ${cpu_value[8]};  green_color ":" ${thread_count[$index3]}
    done
}

# display memory information by dmidecode type 17
function show_mem_info() {
    echo -e " ---------------- Memory Information ---------------- "
    dmidecode -t 17 > dmidecode_17.tmp
    total_line=$(cat dmidecode_17.tmp |wc -l)
    mem_total=$(cat dmidecode_17.tmp | grep -c 'Memory Device')
    mem_array=(`cat dmidecode_17.tmp |grep -n "Memory Device" |awk -F':' '{print $1}'`)
    local index
    for ((index=0; index<${#mem_array[@]}; index++))
    do
        if [[ ${index} -eq `expr $mem_total - 1` ]];then
            current_mem=$(cat dmidecode_17.tmp |sed -n "${mem_array[$index]},${total_line}p")
        else
            let n_index=$index+1
            current_mem=$(cat dmidecode_17.tmp |sed -n "${mem_array[$index]},${mem_array[$n_index]}p")
        fi
        local mem_locator=$(echo "$current_mem"|grep "Locator" |grep -v "Bank"| awk -F':' '{print $2}')
        local mem_form=$(echo "$current_mem"|grep "Form Factor:" | awk -F':' '{print $2}')
        if [[ $mem_form =~ "Unknown" ]];then
            red_color "$mem_locator" " Null"
            continue
        fi
        local mem_type=$(echo "$current_mem"|grep "Type:" | awk -F':' '{print $2}')
        if [[ $mem_type =~ "Unknown" ]];then
            red_color "$mem_locator" " Null"
            continue
        fi
        local mem_vendor=$(echo "$current_mem"|grep "Manufacturer:" | awk -F':' '{print $2}')
        if [[ $mem_vendor =~ "Unknown" ]];then
            red_color "$mem_locator" " Null"
            continue
        fi
        local mem_part=$(echo "$current_mem"|grep "Part Number" | awk -F':' '{print $2}')
        local mem_serial=$(echo "$current_mem"|grep "Serial Number" | awk -F':' '{print $2}')
        local mem_speed=$(echo "$current_mem"|grep -E "Config.*Speed" | awk -F':' '{print $2}')
        green_color "$mem_locator" "$mem_form" "$mem_type" "$mem_vendor" "$(echo $mem_part)" "$(echo $mem_serial)" "$mem_speed"
    done
    rm -rf dmidecode_17.tmp
}

# display network card information by lspci and ethtool
function show_network_info() {
    echo -e " ---------------- Network Information ---------------- "
    eth_title=(
        [0]="MAC Address" \
        [1]="Network Speed" \
        [2]="Link Status" \
        [3]="Bus Address" \
        [4]="Driver Name" \
        [5]="Driver Version" \
        [6]="Firmware Version"
    )
    # check use ip or ifconfig
    command -v ifconfig > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        local network_port=$(ifconfig -a|grep flags|awk -F ":" '{print $1}' | sort | egrep -v 'ib|inet6|lo|bond|virbr0*')
        local eth_name
        for eth_name in $network_port
        do
            blue_color $eth_name

            local eth_mac
            eth_mac=$(ifconfig -a ${eth_name} | grep -i "hwaddr" | awk '{print $NF}')
            if [ -z "$eth_mac" ]; then
                eth_mac=$(ifconfig -a ${eth_name} | grep -i ether | awk '{print $2}')
            fi
            if [ -z "$eth_mac" ]; then 
                eth_mac="Null"
            fi
            local eth_speed
            eth_speed=$(ethtool ${eth_name} 2>/dev/null | grep "Speed" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_link
            eth_link=$(ethtool ${eth_name} 2>/dev/null | grep "Link detected" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_bus
            eth_bus=$(ethtool -i ${eth_name} | grep bus-info | awk '{print $2}')
            local eth_driver_name
            eth_driver_name=$(ethtool -i ${eth_name} | grep driver| awk '{print $2}')
            local eth_driver_version
            eth_driver_version=$(ethtool -i ${eth_name} | grep "^version" | awk '{print $2}')
            local eth_firmware_version
            eth_firmware_version=$(ethtool -i ${eth_name} | grep -i firmware-version | awk -F':' '{print $NF}')

            eth_value=(
                [0]=$(echo ${eth_mac}) \
                [1]=$(echo ${eth_speed}) \
                [2]=$(echo ${eth_link}) \
                [3]=$(echo ${eth_bus}) \
                [4]=$(echo ${eth_driver_name}) \
                [5]=$(echo ${eth_driver_version}) \
                [6]=$(echo ${eth_firmware_version})
            )
            local index
            for ((index=0; index<${#eth_title[@]}; index++));do
                if [[ -z ${eth_value[$index]} ]]; then
                    white_color ${eth_title[$index]}
                    red_color ": Null" 
                else
                    white_color "${eth_title[$index]}"
                    green_color ":" "${eth_value[$index]}"
                fi
            done
        done
    else
        local network_port=$(ip ad |awk '/state/ {print $2}'| sed 's/://' | sort |egrep -v 'ib|inet6|lo|bond|virbr0*')
        local eth_name
        for eth_name in $network_port
        do
            blue_color $eth_name

            local eth_mac
            eth_mac=$(ip link show ${eth_name} |awk '/link/ {print $2}')
            if [ -z "$eth_mac" ]; then
                eth_mac=$(ip link show ${eth_name} |awk '/ether/ {print $2}')
            fi
            if [ -z "$eth_mac" ]; then 
                eth_mac="Null"
            fi
            local eth_speed
            eth_speed=$(ethtool ${eth_name} 2>/dev/null | grep "Speed" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_link
            eth_link=$(ethtool ${eth_name} 2>/dev/null | grep "Link detected" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_bus
            eth_bus=$(ethtool -i ${eth_name} | grep bus-info | awk '{print $2}')
            local eth_driver_name
            eth_driver_name=$(ethtool -i ${eth_name} | grep driver| awk '{print $2}')
            local eth_driver_version
            eth_driver_version=$(ethtool -i ${eth_name} | grep "^version" | awk '{print $2}')
            local eth_firmware_version
            eth_firmware_version=$(ethtool -i ${eth_name} | grep -i firmware-version | awk -F':' '{print $NF}')

            eth_value=(
                [0]=$(echo ${eth_mac}) \
                [1]=$(echo ${eth_speed}) \
                [2]=$(echo ${eth_link}) \
                [3]=$(echo ${eth_bus}) \
                [4]=$(echo ${eth_driver_name}) \
                [5]=$(echo ${eth_driver_version}) \
                [6]=$(echo ${eth_firmware_version})
            )
            local index
            for ((index=0; index<${#eth_title[@]}; index++));do
                if [[ -z ${eth_value[$index]} ]]; then
                    white_color ${eth_title[$index]}
                    red_color ": Null" 
                else
                    white_color "${eth_title[$index]}"
                    green_color ":" "${eth_value[$index]}"
                fi
            done
        done
    fi
}
# display IB card information by lspci

# display raid card information
show_raid_info() {
    echo -e " ---------------- RAID Card Information ---------------- "
    raid_title=(
        [0]="Product Name" \
        [1]="Serial Number" \
        [2]="PCI Address" \
        [3]="Firmware Version" \
        [4]="Driver Name" \
        [5]="Driver Version"
    )
    broadcom_tool="/opt/MegaRAID/storcli/storcli64"
    pmc_tool="arcconf"
    huawei_tool="/opt/hiraidadm/hiraidadm"

    broadcom_num=$(${broadcom_tool} show ctrlcount nolog 2>/dev/null |grep "Controller Count" |awk '{print $NF}')
    pmc_num=$(${pmc_tool} LIST 2>/dev/null |grep "Controllers found" |awk '{print $NF}')
    huawei_num=$(${huawei_tool} show ctrlcount 2>/dev/null |grep "ctrlcount" |awk -F':' '{print $NF}')
    if [[ ${broadcom_num} -eq 0 ]] && [[ ${pmc_num} -eq 0 ]] && [[ ${huawei_num} -eq 0 ]]; then
        red_color "No Controller found."
        return
    fi

    # Display Broadcom raid card information
    if [[ ! -z $broadcom_num ]];then
        local index
        for ((index=0;index<$broadcom_num;index++))
        do
            # display Broadcom raid card information using storcli
            blue_color "Broadcom Controller "$index
            ${broadcom_tool} /c$index show nolog > broadcom_$index.tmp 2>&1
            local broadcom_product=$(cat broadcom_$index.tmp |grep "Product Name" |awk -F'=' '{print $2}')
            local broadcom_serial=$(cat broadcom_$index.tmp |grep "Serial Number" |awk -F'=' '{print $2}')
            local broadcom_pci=$(cat broadcom_$index.tmp |grep "PCI Address" |awk -F'=' '{print $2}')
            local broadcom_firmware=$(cat broadcom_$index.tmp |grep "FW Version" |awk -F'=' '{print $2}')
            local broadcom_driver_name=$(cat broadcom_$index.tmp |grep "Driver Name" |awk -F'=' '{print $2}')
            local broadcom_driver_version=$(cat broadcom_$index.tmp |grep "Driver Version" |awk -F'=' '{print $2}')

            broadcom_value=(
                [0]=$(echo ${broadcom_product}) \
                [1]=$(echo ${broadcom_serial}) \
                [2]=$(echo ${broadcom_pci}) \
                [3]=$(echo ${broadcom_firmware}) \
                [4]=$(echo ${broadcom_driver_name}) \
                [5]=$(echo ${broadcom_driver_version})
            )
            local index1
            for ((index1=0; index1<${#raid_title[@]}; index1++));do
                if [[ -z ${broadcom_value[$index1]} ]]; then
                    white_color ${raid_title[$index1]}
                    red_color ": Null" 
                else
                    white_color "${raid_title[$index1]}"
                    green_color ":" "${broadcom_value[$index1]}"
                fi
            done
            rm -f broadcom_$index.tmp
        done
    fi

    # Display Huawei raid card information
    if [[ ! -z $huawei_num ]];then
        local index
        for ((index=0;index<$huawei_num;index++))
        do
            # display Huawei raid card information using hiraidadm
            blue_color "Huawei Controller "$index
            ${huawei_tool} c$index show status > huawei_$index.tmp 2>&1
            local huawei_product=$(cat huawei_$index.tmp |grep "Board Name" |awk -F'|' '{print $2}')
            local huawei_serial=$(cat huawei_$index.tmp |grep "Board SN" |awk -F'|' '{print $2}')
            local huawei_pci_bus=$(cat huawei_$index.tmp |grep "Bus Number" |awk -F'|' '{print $2}')
            local huawei_pci_device=$(cat huawei_$index.tmp |grep "Device Number" |awk -F'|' '{print $2}')
            local huawei_pci_function=$(cat huawei_$index.tmp |grep "Function Number" |awk -F'|' '{print $2}')
            local huawei_pci=$(echo ${huawei_pci_bus}):$(echo ${huawei_pci_device}).$(echo ${huawei_pci_function})
            local huawei_firmware_num=$(cat huawei_$index.tmp |grep "Current FW" |awk -F'|' '{print $2}')
            local huawei_firmware=$(cat huawei_$index.tmp |grep "FW Version$(echo ${huawei_firmware_num})" |awk -F'|' '{print $2}')
            local huawei_driver_name="hiraid"
            local huawei_driver_version=$(modinfo hiraid |grep "version" |awk -F':' '{print $2}')

            huawei_value=(
                [0]=$(echo ${huawei_product}) \
                [1]=$(echo ${huawei_serial}) \
                [2]=$(echo ${huawei_pci}) \
                [3]=$(echo ${huawei_firmware}) \
                [4]=$(echo ${huawei_driver_name}) \
                [5]=$(echo ${huawei_driver_version})
            )
            local index1
            for ((index1=0; index1<${#raid_title[@]}; index1++));do
                if [[ -z ${huawei_value[$index1]} ]]; then
                    white_color ${raid_title[$index1]}
                    red_color ": Null" 
                else
                    white_color "${raid_title[$index1]}"
                    green_color ":" "${huawei_value[$index1]}"
                fi
            done
            rm -f huawei_$index.tmp
        done
    fi

    # Display PMC information
    if [[ ! -z ${pmc_num} ]]; then
        local index2
        for ((index2=1;index2<=$pmc_num;index2++))
        do
            # display PMC information using arcconf
            blue_color "PMC Controller "$index2
            ${pmc_tool} GETCONFIG $index2 > pmc_$index2.tmp 2>&1
            local pmc_product=$(grep "Controller Model" pmc_$index2.tmp |awk -F':' '{print $NF}')
            local pmc_serial=$(grep "Controller Serial Number" pmc_$index2.tmp |awk -F':' '{print $NF}')
            local pmc_pci=$(grep "PCI Address" pmc_$index2.tmp |awk -F':' '{out=""; for(i=5;i<=NF;i++){out=out$i":"}; print out}')
            local pmc_firmware=$(${pmc_tool} GETVERSION $index2 |grep "Firmware" |awk -F':' '{print $2}')
            local pmc_driver_name=$(cat pmc_$index2.tmp |grep "Driver Name" |awk -F':' '{print $2}')
            local pmc_driver_version=$(${pmc_tool} GETVERSION $index2 |grep "Driver" |awk -F':' '{print $2}')

            pmc_value=(
                [0]=$(echo ${pmc_product}) \
                [1]=$(echo ${pmc_serial}) \
                [2]=$(echo ${pmc_pci%?}) \
                [3]=$(echo ${pmc_firmware}) \
                [4]=$(echo ${pmc_driver_name}) \
                [5]=$(echo ${pmc_driver_version})
            )
            local index3
            for ((index3=0; index3<${#raid_title[@]}; index3++));do
                if [[ -z ${pmc_value[$index3]} ]]; then
                    white_color ${raid_title[$index3]}
                    red_color ": Null" 
                else
                    white_color "${raid_title[$index3]}"
                    green_color ":" "${pmc_value[$index3]}"
                fi
            done
            rm -f pmc_$index2.tmp
        done
    fi
}

# display hard disk(HDD & SSD) information by smartctl --scan
function show_disk_info() {
    echo -e " ---------------- Disk Information ---------------- "
    local disk_total=$(smartctl --scan |grep -c -v "nvme")
    if [[ ${disk_total} -eq 0 ]];then
        red_color "No disk found."
    fi
    # show direct disk information
    local direct_disk=$(smartctl --scan |grep -E -v "nvme|megaraid" |awk '{print $1}')
    for direct_name in ${direct_disk}
    do
        blue_color ${direct_name}
        smartctl -i ${direct_name} > direct_disk.tmp
        cat direct_disk.tmp |grep -E "Vendor|device lacks SMART" > /dev/null 2>&1
        if [[ $? -eq 0 ]];then
            local disk_title=(
                [0]="Vendor\t\t" \
                [1]="Product\t\t" \
                [2]="Revision\t" \
                [3]="User Capacity" \
                [4]="Serial Number" \
                [5]="Device type"
            )
            local disk_value=(
                [0]=$(echo $(cat direct_disk.tmp |grep "Vendor:" |awk -F':' '{print $2}')) \
                [1]=$(echo $(cat direct_disk.tmp |grep "Product:" |awk -F':' '{print $2}')) \
                [2]=$(echo $(cat direct_disk.tmp |grep "Revision:" |awk -F':' '{print $2}')) \
                [3]=$(echo $(cat direct_disk.tmp |grep "User Capacity:" |awk '{print $5 $6}'| cut -f2 -d "[" | cut -f1 -d "]")) \
                [4]=$(echo $(cat direct_disk.tmp |grep "Serial number:" |awk -F':' '{print $2}')) \
                [5]=$(echo $(cat direct_disk.tmp |grep "Device type:" |awk -F':' '{print $2}'))
            )
        else
            local disk_title=(
                [0]="Device Model" \
                [1]="Serial Number" \
                [2]="Firmware Version" \
                [3]="User Capacity" \
                [4]="Rotation Rate" \
                [5]="Form Factor"
            )
            local disk_value=(
                [0]=$(echo $(cat direct_disk.tmp |grep "Device Model:" |awk -F':' '{print $2}')) \
                [1]=$(echo $(cat direct_disk.tmp |grep "Serial Number:" |awk -F':' '{print $2}')) \
                [2]=$(echo $(cat direct_disk.tmp |grep "Firmware Version:" |awk -F':' '{print $2}')) \
                [3]=$(echo $(cat direct_disk.tmp |grep "User Capacity:" |awk '{print $5 $6}'| cut -f2 -d "[" | cut -f1 -d "]")) \
                [4]=$(echo $(cat direct_disk.tmp |grep "Rotation Rate:" |awk -F':' '{print $2}')) \
                [5]=$(echo $(cat direct_disk.tmp |grep "Form Factor:" |awk -F':' '{print $2}'))
            )
        fi
        local index
        for ((index=0; index<${#disk_title[@]}; index++));do
            if [[ -z ${disk_value[$index]} ]]; then
                white_color ${disk_title[$index]}
                red_color ": Null" 
            else
                white_color "${disk_title[$index]}"
                green_color ":" "${disk_value[$index]}"
            fi
        done
        rm -rf direct_disk.tmp
    done

    # show disk under controller information
    local disk_title=(
        [0]="Device Model" \
        [1]="Serial Number" \
        [2]="Firmware Version" \
        [3]="User Capacity" \
        [4]="Rotation Rate" \
        [5]="Form Factor"
    )
    local ctrl_total=$(smartctl --scan |grep -c -E -v "nvme|scsi")
    blue_color "Controller Disk"
    local index1
    for ((index1=1; index1<=${ctrl_total}; index1++))
    do
        local ctrl_name=$(smartctl --scan |grep -E -v "nvme|scsi" |awk '{print $1 " " $2 " " $3}' |sed -n ${index1}p)
        smartctl -a ${ctrl_name} > ctrl_disk.tmp
        local disk_value=(
            [0]=$(echo $(cat ctrl_disk.tmp |grep -E "Device Model:|Product:" |awk -F':' '{print $2}')) \
            [1]=$(echo $(cat ctrl_disk.tmp |grep -E "Serial Number:|Serial number:" |awk -F':' '{print $2}')) \
            [2]=$(echo $(cat ctrl_disk.tmp |grep -E "Firmware Version:|Revision:" |awk -F':' '{print $2}')) \
            [3]=$(echo $(cat ctrl_disk.tmp |grep "User Capacity:" |awk '{print $5 $6}'| cut -f2 -d "[" | cut -f1 -d "]")) \
            [4]=$(echo $(cat ctrl_disk.tmp |grep "Rotation Rate:" |awk -F':' '{print $2}')) \
            [5]=$(echo $(cat ctrl_disk.tmp |grep "Form Factor:" |awk -F':' '{print $2}'))
        )
        local index2
        for ((index2=0; index2<${#disk_title[@]}; index2++));do
            if [[ -z ${disk_value[$index2]} ]]; then
                white_color ${disk_title[$index2]}
                red_color ": Null" 
            else
                white_color "${disk_title[$index2]}"
                green_color ":" "${disk_value[$index2]}"
            fi
        done
        rm -rf ctrl_disk.tmp
        echo -e ""
    done
} 

# display nvme information by nvme
function show_nvme_info() {
    echo -e " ---------------- NVME Information ---------------- "
    local nvme_total=$(nvme list 2>/dev/null |grep -c -E "/dev/nvme.*")
    if [[ ${nvme_total} -eq 0 ]];then
        red_color "No NVME Device found."
    fi
    local nvme_title=(
        [0]="NVME Node\t"
        [1]="NVME SN\t\t"
        [2]="NVME Model"
        [3]="NVME Usage\t"
        [4]="Firmware Version"
    )
    local index
    for ((index=1;index<=$nvme_total;index++))
    do
        blue_color "NVME "$index
        local nvme_value=(
            [0]=$(echo $(nvme list |grep "/dev" |awk '{print $1}' |sed -n ${index}p))
            [1]=$(echo $(nvme list |grep "/dev" |awk '{print $2}' |sed -n ${index}p))
            [2]=$(echo $(nvme list |grep "/dev" |awk '{print $3 " " $4}' |sed -n ${index}p))
            [3]=$(echo $(nvme list |grep "/dev" |awk '{print $(NF-7) $(NF-6) $(NF-8) $(NF-10) $(NF-9)}' |sed -n ${index}p))
            [4]=$(echo $(nvme list |grep "/dev" |awk '{print $NF}' |sed -n ${index}p))
        )
        local index1
        for ((index1=0; index1<${#nvme_title[@]}; index1++));do
            if [[ -z ${nvme_value[$index1]} ]]; then
                white_color ${nvme_title[$index1]}
                red_color ": Null" 
            else
                white_color "${nvme_title[$index1]}"
                green_color ":" "${nvme_value[$index1]}"
            fi
        done
    done
}

# display power supply information by dmidecode type 39
function show_psu_info() {
    echo -e " ---------------- PSU Information ---------------- "
    local psu_total=$(dmidecode -t 39 |grep -c "System Power Supply")
    if [[ ${psu_total} -eq 0 ]];then
        red_color "No Power Supply found."
        return
    fi
    local psu_title=(
        [0]="PSU Locator" \
        [1]="PSU Name\t" \
        [2]="Manufacturer" \
        [3]="Serial Number" \
        [4]="Part Number" \
        [5]="Power Capacity" \
        [6]="PSU Status\t" \
    )
    local index
    for ((index=1;index<=$psu_total;index++))
    do
        blue_color "PSU "$index
        local psu_value=(
            [0]=$(echo $(dmidecode -t 39 |grep "Location:" |awk -F':' '{print $2}' |sed -n ${index}p))
            [1]=$(echo $(dmidecode -t 39 |grep "Name:" |awk -F':' '{print $2}' |sed -n ${index}p))
            [2]=$(echo $(dmidecode -t 39 |grep "Manufacturer:" |awk -F':' '{print $2}' |sed -n ${index}p))
            [3]=$(echo $(dmidecode -t 39 |grep "Serial Number:" |awk -F':' '{print $2}' |sed -n ${index}p))
            [4]=$(echo $(dmidecode -t 39 |grep "Model Part Number:" |awk -F':' '{print $2}' |sed -n ${index}p))
            [5]=$(echo $(dmidecode -t 39 |grep "Max Power Capacity" |awk -F':' '{print $2}' |sed -n ${index}p))
            [6]=$(echo $(dmidecode -t 39 |grep "Status:" |awk -F':' '{print $2}' |sed -n ${index}p))
        )
        local index1
        for ((index1=0; index1<${#psu_title[@]}; index1++));do
            if [[ -z ${psu_value[$index1]} ]]; then
                white_color ${psu_title[$index1]}
                red_color ": Null" 
            else
                white_color "${psu_title[$index1]}"
                green_color ":" "${psu_value[$index1]}"
            fi
        done
    done
}

show_system_info
show_board_info
show_bios_info
show_bmc_info
show_cpu_info
show_mem_info
show_network_info
show_raid_info
show_disk_info
show_nvme_info
show_psu_info