#!/bin/bash

dmesg_blacklist=(
    [0]="fail"
    [1]="error"
)

dmesg_whitelist=(
    [0]="Error Record Serialization Table (ERST) support is initialized."
    [1]="failed to assign"
    [2]="module verification failed: signature and/or required key missing"
    [3]="misc intel_ifs_0: ifs file"
    [4]="cma: Failed to reserve 512 MiB"
    [5]="no SMART Error Log, ignoring -l error"
    [6]="arm_spe_pmu: probe of arm,spe-v1 failed with error -1"
    [7]="\/cycle_test\/error_log"
    [8]="+ grep -qEi"
    [9]="SMART Prefailure Attribute"
    [10]="hub doesn't have any ports"
    [11]="cma: cma_alloc: alloc failed"
)

messages_blacklist=(
    [0]="fail"
    [1]="error"
)

messages_whitelist=(
    [0]="Error Record Serialization Table (ERST) support is initialized."
    [1]="pam_faillock"
    [2]="lvscan --ignorelockingfailure"
    [3]="Hardware RNG Device"
    [4]="failed to assign"
    [5]="\[hwrng \]: Initialization Failed"
    [6]="Error: Connection activation failed: No suitable device found for this connection"
    [7]="USER_LOGIN"
    [8]="USER_ERR"
    [9]="USER_AUTH"
    [10]="Failed publickey for"
    [11]="Failed password for"
    [12]="module verification failed: signature and/or required key missing"
    [13]="killall -SIGHUP irqbalance"
    [14]="misc intel_ifs_0: ifs file"
    [15]="nvdimm-master.blob: No such file"
    [16]="ldapdb_canonuser_plug_init() failed in sasl_canonuser_add_plugin()"
    [17]="Unit dbus-org.freedesktop.resolve1.service not found"
    [18]="cma: Failed to reserve 512 MiB"
    [19]="no SMART Error Log, ignoring -l error"
    [20]="arm_spe_pmu: probe of arm,spe-v1 failed with error -1"
    [21]="\/cycle_test\/error_log"
    [22]="+ grep -qEi"
    [23]="SMART Prefailure Attribute"
    [24]="hub doesn't have any ports"
    [25]="cma: cma_alloc: alloc failed"
    [26]="Invalid IP4 prefix"
    [27]="connections-load"
)

sel_blacklist=(
    [0]="IERR"
    [1]="Thermal Trip"
    [2]="Configuration Error"
    [3]="CATERR"
    [4]="Uncorrectable CPU-complex Error"
    [5]="Throttled"
    [6]="Machine check exception"
    [7]="Correctable ECC"
    [8]="Uncorrectable ECC"
    [9]="Memory Scrub Failed"
    [10]="Memory Device Disabled"
    [11]="Power Supply Failure detected"
    [12]="Predictive Failure"
    [13]="Power Supply lost"
    [14]="Lower Non-critical - going low"               
    [15]="Upper Non-critical - going high"               
    [16]="transition to Non-Critical from OK"
    [17]="Lower Critical - going low"                          
    [18]="Upper Critical - going high"                        
    [19]="transition to Critical from less severe"
    [20]="Lower Non-recoverable - going low"         
    [21]="Upper Non-recoverable - going high"    
    [22]="transition to Non-recoverable from less severe"
    [23]="transition to Critical from Non-recoverable"
    [24]="transition to Non-recoverable"
    [25]="Predictive Failure asserted"
    [26]="Lower Non-critical - going high"                 
    [27]="Upper Non-critical - going low"     
    [28]="Lower Critical - going high"                
    [29]="Upper Critical - going low"                  
    [30]="Lower Non-recoverable - going high"  
    [31]="Upper Non-recoverable - going low"      
    [32]="transition to Non-Critical from more severe"
    [33]="Drive Fault"
    [34]="Lower Non-critical going low"               
    [35]="Upper Non-critical going high"               
    [36]="Lower Critical going low"                          
    [37]="Upper Critical going high"                        
    [38]="Lower Non-recoverable going low"         
    [39]="Upper Non-recoverable going high"    
    [40]="Lower Non-critical going high"                 
    [41]="Upper Non-critical going low"     
    [42]="Lower Critical going high"                
    [43]="Upper Critical going low"                  
    [44]="Lower Non-recoverable going high"  
    [45]="Upper Non-recoverable going low"      
    [46]="Bus Correctable error"
)

function white_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7;echo -ne "$_TEXT\t"   
}

function red_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7;echo -ne "\033[31m$_TEXT\033[0m\n" 	      
}

function green_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9;echo -ne "\033[32m$_TEXT\033[0m\n" 
}

function yellow_color (){
    _TEXT=$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9;echo -ne "\033[1;33m$_TEXT\033[0m\n"
}

function system_log_check() {
    # collect system log
    local log_dir=$1"/2.System_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    dmesg > ${log_dir}/${log_file}_dmesg.log
    if [[ -f /var/log/messages ]]; then
        cp /var/log/messages "${log_dir}/${log_file}_messages.log"
    elif [[ -f /var/log/syslog ]]; then
        cp /var/log/syslog "${log_dir}/${log_file}_messages.log"
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl --no-pager -o short-traditional > "${log_dir}/${log_file}_messages.log" 2>/dev/null || true
    else
        : > "${log_dir}/${log_file}_messages.log"
    fi
    sync
    # check system log
    local index
    local index1
    for ((index=0; index<${#dmesg_blacklist[@]}; index++));do
        grep -i "${dmesg_blacklist[$index]}" ${log_dir}/${log_file}_dmesg.log > /dev/null 2>&1
        if [[ $? -eq 0 ]]; then
            grep -i "${dmesg_blacklist[$index]}" ${log_dir}/${log_file}_dmesg.log | while read line
            do
                for ((index1=0; index1<${#dmesg_whitelist[@]}; index1++));do
                    local dmesg_counter=0
                    echo "$line" |grep -i "${dmesg_whitelist[$index1]}" > /dev/null 2>&1
                    if [[ $? -ne 0 ]]; then
                        ((dmesg_counter++))
                    else
                        local dmesg_counter=0
                        break
                    fi
                done
                if [[ $dmesg_counter -ne 0 ]]; then
                    echo "$line" >> ${error_log_dir}/${log_file}_dmesg_error.log
                fi
            done
        fi
    done
    local index2
    local index3
    for ((index2=0; index2<${#messages_blacklist[@]}; index2++));do
        grep -i "${messages_blacklist[$index2]}" ${log_dir}/${log_file}_messages.log > /dev/null 2>&1
        if [[ $? -eq 0 ]]; then
            grep -i "${messages_blacklist[$index2]}" ${log_dir}/${log_file}_messages.log | while read line
            do
                for ((index3=0; index3<${#messages_whitelist[@]}; index3++));do
                    local messages_counter=0
                    echo "$line" |grep -i "${messages_whitelist[$index3]}" > /dev/null 2>&1
                    if [[ $? -ne 0 ]]; then
                        ((messages_counter++))
                    else
                        local messages_counter=0
                        break
                    fi
                done
                if [[ $messages_counter -ne 0 ]]; then
                    echo "$line" >> ${error_log_dir}/${log_file}_messages_error.log
                fi
            done
        fi
    done
    if [[ -f ${error_log_dir}/${log_file}_dmesg_error.log ]]; then
        white_color "[dmesg info]"
        red_color "[FAIL]" "[${log_file}_dmesg_error.log]"
    else
        white_color "[dmesg info]"
        green_color "[PASS]"
    fi
    if [[ -f ${error_log_dir}/${log_file}_messages_error.log ]]; then
        white_color "[messages]"
        red_color "[FAIL]" "[${log_file}_messages_error.log]"
    else
        white_color "[messages]"
        green_color "[PASS]"
    fi
    if [[ -f /var/log/messages ]]; then
        echo "" > /var/log/messages 2>/dev/null || true
    elif [[ -f /var/log/syslog ]]; then
        echo "" > /var/log/syslog 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl --rotate >/dev/null 2>&1 || true
    fi
    dmesg -c > /dev/null 2>&1
    sync
}

function bmc_sdr_check() {
    # check if sdr elist no reading information should not change
    local log_dir=$1"/3.SDR_elist_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    ipmitool sdr elist > ${log_dir}/${log_file}_sdr_elist.log
    if [[ ${log_file} -ne 1 ]]; then
        # local first_sdr=$(ls ${log_dir} |grep -E "^1_.*")
		local first_sdr=$(ls ${log_dir} |grep -E "^2_.*")
        if [[ ! -z $first_sdr ]]; then
            local first_noreading=$(grep -c "No Reading" ${log_dir}/${first_sdr})
            # Add sensor check retry 4 times
            local retry_time
            for retry_time in `seq 4`
            do
                local now_noreading=$(grep -c "No Reading" ${log_dir}/${log_file}_sdr_elist.log)
                if [[ ${first_noreading} -ne ${now_noreading} ]]; then
                    if [[ $retry_time -eq 4 ]]; then
                        diff ${log_dir}/${first_sdr} ${log_dir}/${log_file}_sdr_elist.log |grep "No Reading" > ${error_log_dir}/${log_file}_sdr_error.log
                        break
                    fi
                else
                    # record retry times for every loop
                    echo "Retry times: $retry_time" >> ${log_dir}/${log_file}_sdr_elist.log
                    break
                fi
                sleep 5
                ipmitool sdr elist > ${log_dir}/${log_file}_sdr_elist.log
            done
        fi
    fi
    if [[ -f ${error_log_dir}/${log_file}_sdr_error.log ]]; then
        white_color "[sdr elist]"
        red_color "[FAIL]" "[${log_file}_sdr_error.log]"
    else
        white_color "[sdr elist]"
        green_color "[PASS]"
    fi
}

function bmc_sel_check() {
    # check sel elist information if errors / fail
    local log_dir=$1"/4.SEL_elist_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    ipmitool sel elist > ${log_dir}/${log_file}_sel_elist.log 2>&1
    ipmitool sel elist -vv > ${log_dir}/${log_file}_sel_elist_vv.log 2>&1
    ipmitool sel writeraw ${log_dir}/${log_file}_sel_raw.bin >/dev/null 2>&1

    local index
    for ((index=0; index<${#sel_blacklist[@]}; index++));do
        grep -i "${sel_blacklist[$index]}" ${log_dir}/${log_file}_sel_elist.log > /dev/null 2>&1
        if [[ $? -eq 0 ]]; then
            grep -i "${sel_blacklist[$index]}" ${log_dir}/${log_file}_sel_elist.log >> ${error_log_dir}/${log_file}_sel_elist_error.log
        fi
    done
    ls ${error_log_dir}/${log_file}_sel*error.log > /dev/null 2>&1
    if [[ $? -ne 0 ]]; then
        white_color "[sel elist]"
        green_color "[PASS]"
    else
        white_color "[sel elist]"
        red_color "[FAIL]" "[${log_file}_sel_elist_error.log]"
    fi
    ipmitool sel clear > /dev/null 2>&1
}

function disk_info_check() {
    # check disk smart information if errors / fail
    local log_dir=$1"/5.Disk_info_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    for drive in $(ls /dev/[h\|s]d* 2>/dev/null |grep -v [0-9]$|sed 's/\/dev\///' ; ls /dev/nvme*n* 2>/dev/null |grep -v /dev/nvme.*p.* |sed 's/\/dev\///')
    do
        if [ ! -z $(echo $drive|grep nvme) ];then
            nvme smart-log /dev/${drive} > ${log_dir}/${log_file}_smartinfo_${drive}.log
            # record disk label and serial number to check
            local nvme_serial=$(nvme list |grep ${drive} |awk '{print $2}')
            echo -e "$drive ${nvme_serial}" >> ${log_dir}/${log_file}_diskinfo.log
            # nvme disk check "critical_warning" and "media_errors"
            local nvme_warn=$(grep "critical_warning" ${log_dir}/${log_file}_smartinfo_${drive}.log |awk '{print $NF}')
            local nvme_error=$(grep "media_errors" ${log_dir}/${log_file}_smartinfo_${drive}.log |awk '{print $NF}')
            if [[ ! -z ${nvme_warn} ]] && [[ ${nvme_warn} -ne 0 ]]; then
                grep "critical_warning" ${log_file}_smartinfo_${drive}.log >> ${error_log_dir}/${log_file}_smartinfo_${drive}_error.log
            fi
            if [[ ! -z ${nvme_warn} ]] && [[ ${nvme_warn} -ne 0 ]]; then
                grep "media_errors" ${log_file}_smartinfo_${drive}.log >> ${error_log_dir}/${log_file}_smartinfo_${drive}_error.log
            fi
        else
            # hdd/ssd disk check Attribute 197 199
            smartctl -a /dev/${drive} > ${log_dir}/${log_file}_smartinfo_${drive}.log
            # record disk label and serial number to check
            local disk_serial=$(cat ${log_dir}/${log_file}_smartinfo_${drive}.log |grep -i "Serial Number" |awk -F':' '{print $2}')
            echo -e "$drive ${disk_serial}" >> ${log_dir}/${log_file}_diskinfo.log
            local reallocate_sector=$(grep "Reallocated_Sector_Ct" ${log_dir}/${log_file}_smartinfo_${drive}.log |awk '{print $NF}')
            local crc_error=$(grep "UDMA_CRC_Error_Count" ${log_dir}/${log_file}_smartinfo_${drive}.log |awk '{print $NF}')
            local self_test=$(grep "SMART overall-health" ${log_dir}/${log_file}_smartinfo_${drive}.log |awk '{print $NF}')
            if [[ ! -z ${reallocate_sector} ]] && [[ ${reallocate_sector} -ne 0 ]]; then
                grep "Reallocated_Sector_Ct" ${log_dir}/${log_file}_smartinfo_${drive}.log >> ${error_log_dir}/${log_file}_smartinfo_${drive}_error.log
            fi
            if [[ ! -z ${crc_error} ]] && [[ ${crc_error} -ne 0 ]]; then
                grep "UDMA_CRC_Error_Count" ${log_dir}/${log_file}_smartinfo_${drive}.log >> ${error_log_dir}/${log_file}_smartinfo_${drive}_error.log
            fi
            if [[ ! -z ${self_test} ]] && [[ ${self_test} != "PASSED" ]]; then
                grep "SMART overall-health" ${log_dir}/${log_file}_smartinfo_${drive}.log >> ${error_log_dir}/${log_file}_smartinfo_${drive}_error.log
            fi        
        fi
    done
    # use smartctl scan to get Broadcom megaraid smart information
    smartctl --scan |grep "megaraid" > /dev/null 2>&1
    if [[ $? -eq 0 ]]; then
        local ctrl_total=$(smartctl --scan |grep -c -E "megaraid")
        local index1
        for ((index1=1; index1<=${ctrl_total}; index1++))
        do
            local ctrl_name=$(smartctl --scan |grep -E "megaraid" |awk '{print $1 " " $2 " " $3}' |sed -n ${index1}p)
            local dev_id=$(echo ${ctrl_name} |awk -F',' '{print $NF}')
            smartctl -a ${ctrl_name} > ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log
            local reallocate_sector=$(grep "Reallocated_Sector_Ct" ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log |awk '{print $NF}')
            local crc_error=$(grep "UDMA_CRC_Error_Count" ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log |awk '{print $NF}')
            local self_test=$(grep "SMART overall-health" ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log |awk '{print $NF}')
            if [[ ! -z ${reallocate_sector} ]] && [[ ${reallocate_sector} -ne 0 ]]; then
                grep "Reallocated_Sector_Ct" ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log >> ${error_log_dir}/${log_file}_smartinfo_megaraid_${dev_id}_error.log
            fi
            if [[ ! -z ${crc_error} ]] && [[ ${crc_error} -ne 0 ]]; then
                grep "UDMA_CRC_Error_Count" ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log >> ${error_log_dir}/${log_file}_smartinfo_megaraid_${dev_id}_error.log
            fi
            if [[ ! -z ${self_test} ]] && [[ ${self_test} != "PASSED" ]]; then
                grep "SMART overall-health" ${log_dir}/${log_file}_smartinfo_megaraid_${dev_id}.log >> ${error_log_dir}/${log_file}_smartinfo_megaraid_${dev_id}_error.log
            fi        
        done
    fi
    local first_disk=$(ls ${log_dir} |grep -E "^1_diskinfo*")
    local first_count=$(cat ${log_dir}/${first_disk} |wc -l)
    local current_count=$(cat ${log_dir}/${log_file}_diskinfo.log |wc -l)
    if [[ ${first_count} -ne ${current_count} ]];then
            touch /tmp/disk_stop_flag
    fi
    if [[ ! -z $first_disk ]]; then
        local first_count=$(cat ${log_dir}/${first_disk} |wc -l)
        local current_count=$(cat ${log_dir}/${log_file}_diskinfo.log |wc -l)
        if [[ ${first_count} -ne ${current_count} ]];then
            local diff_disk=$(diff ${log_dir}/${first_disk} ${log_dir}/${log_file}_diskinfo.log)
            if [[ ! -z ${diff_disk} ]]; then
                echo -e "${diff_disk}" >> ${error_log_dir}/${log_file}_diskinfo_error.log
            fi
        fi
    fi
    ls ${error_log_dir}/${log_file}_diskinfo*error.log > /dev/null 2>&1
    if [[ $? -ne 0 ]]; then
        white_color "[disk info]"
        green_color "[PASS]"
    else
        white_color "[disk info]"
        red_color "[FAIL]" "[${log_file}_diskinfo]"
    fi
    ls ${error_log_dir}/${log_file}_smartinfo*error.log > /dev/null 2>&1
    if [[ $? -ne 0 ]]; then
        white_color "[smart info]"
        green_color "[PASS]"
    else
        white_color "[smart info]"
        red_color "[FAIL]" "[${log_file}_smartinfo]"
    fi
}

function raid_info_check() {
    # check raid card disk fail/error,phy error information
    local log_dir=$1"/6.RAID_info_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    broadcom_tool="/opt/MegaRAID/storcli/storcli64"
    pmc_tool="arcconf"
    huawei_tool="/opt/hiraidadm/hiraidadm"
    broadcom_num=$(${broadcom_tool} show ctrlcount nolog 2>/dev/null |grep "Controller Count" |awk '{print $NF}')
    pmc_num=$(${pmc_tool} LIST 2>/dev/null |grep "Controllers found" |awk '{print $NF}')
    huawei_num=$(${huawei_tool} show ctrlcount 2>/dev/null |grep "ctrlcount" |awk -F':' '{print $NF}')
    if [[ ${broadcom_num} -eq 0 ]] && [[ ${pmc_num} -eq 0 ]] && [[ ${huawei_num} -eq 0 ]]; then
        white_color "[raid info]"
        yellow_color "[SKIP]"
        return
    fi
    if [[ -z ${broadcom_num} ]] && [[ -z ${pmc_num} ]] && [[ -z ${huawei_num} ]]; then
        white_color "[raid info]"
        yellow_color "[SKIP]"
        return
    fi
    # check broadcom raid card information
    if [[ ! -z $broadcom_num ]];then
        local index
        for ((index=0;index<$broadcom_num;index++))
        do
            ${broadcom_tool} /c$index /pall show all nolog | sed -n '/Phy_No Invld_Dwrd_Cnt/,$p' | sed -n '/[0-9]/p' > ${log_dir}/${log_file}_broadcom_${index}_phyerr.log
            while read line;
            do
                local phy_list=($(echo "$line"))
                for((count=1;count<${#phy_list[@]};count++))
                do
                    if [ ${phy_list[$count]} -gt 0 ]; then
                        echo "$line" >> ${error_log_dir}/${log_file}_broadcom_${index}_phyerr_error.log
                        break
                    fi
                done
            done < ${log_dir}/${log_file}_broadcom_${index}_phyerr.log
            ${broadcom_tool} /c$index/eall/sall show all nolog > ${log_dir}/${log_file}_broadcom_${index}_all.log
            grep "Media Error Count" ${log_dir}/${log_file}_broadcom_${index}_all.log >> ${log_dir}/${log_file}_broadcom_${index}_diskerr.log
            grep "Other Error Count" ${log_dir}/${log_file}_broadcom_${index}_all.log >> ${log_dir}/${log_file}_broadcom_${index}_diskerr.log
            grep "Predictive Failure Count" ${log_dir}/${log_file}_broadcom_${index}_all.log >> ${log_dir}/${log_file}_broadcom_${index}_diskerr.log
            while read line;
            do
                local error_count=$(echo $(echo $line |awk -F'=' '{print $NF}'))
                # consider if error_count=N/A, will return [[: N/A: division by 0 (error token is "A")
                if [[ ${error_count} == "N/A" ]]; then
                    continue
                fi
                if [[ ${error_count} -ne 0 ]]; then
                    echo "$line" >> ${error_log_dir}/${log_file}_broadcom_${index}_diskerr_error.log
                fi
            done < ${log_dir}/${log_file}_broadcom_${index}_diskerr.log
        done
    fi

    # check huawei raid card information
    if [[ ! -z $huawei_num ]];then
        local index
        for ((index=0;index<$huawei_num;index++))
        do
            ${huawei_tool} c$index show pdlist | sed -n '/Index Enc/,$p' | sed -n '/[0-9]/p' |while read -r line
            do
                local disk_enc=$(echo "$line" |awk '{print $2}')
                local disk_slot=$(echo "$line" |awk '{print $3}')
                ${huawei_tool} c$index:e$disk_enc:s$disk_slot show phyerror >> ${log_dir}/${log_file}_huawei_${index}_phyall.log
                ${huawei_tool} c$index:e$disk_enc:s$disk_slot show >> ${log_dir}/${log_file}_huawei_${index}_all.log
                
            done
            grep "Invalid Dword Count" ${log_dir}/${log_file}_huawei_${index}_phyall.log >> ${log_dir}/${log_file}_huawei_${index}_phyerr.log
            grep "Run Disparity Err Count" ${log_dir}/${log_file}_huawei_${index}_phyall.log >> ${log_dir}/${log_file}_huawei_${index}_phyerr.log
            grep "Loss Of Dword Syn Count" ${log_dir}/${log_file}_huawei_${index}_phyall.log >> ${log_dir}/${log_file}_huawei_${index}_phyerr.log
            grep "Phy Reset Problem Count" ${log_dir}/${log_file}_huawei_${index}_phyall.log >> ${log_dir}/${log_file}_huawei_${index}_phyerr.log
            grep "Media Error Count" ${log_dir}/${log_file}_huawei_${index}_all.log >> ${log_dir}/${log_file}_huawei_${index}_diskerr.log
            grep "Other Error Count" ${log_dir}/${log_file}_huawei_${index}_all.log >> ${log_dir}/${log_file}_huawei_${index}_diskerr.log
            # grep "Prefail" ${log_dir}/${log_file}_huawei_${index}_all.log >> ${log_dir}/${log_file}_huawei_${index}_diskerr.log
            while read line;
            do
                local error_count=$(echo $(echo $line |awk -F'|' '{print $NF}'))
                # consider if error_count=N/A, will return [[: N/A: division by 0 (error token is "A")
                if [[ ${error_count} == "N/A" ]]; then
                    continue
                fi
                if [[ ${error_count} -ne 0 ]]; then
                    echo "$line" >> ${error_log_dir}/${log_file}_huawei_${index}_phyerr_error.log
                fi
            done < ${log_dir}/${log_file}_huawei_${index}_phyerr.log
            while read line;
            do
                local error_count=$(echo $(echo $line |awk -F'|' '{print $NF}'))
                # consider if error_count=N/A, will return [[: N/A: division by 0 (error token is "A")
                if [[ ${error_count} == "N/A" ]]; then
                    continue
                fi
                if [[ ${error_count} -ne 0 ]]; then
                    echo "$line" >> ${error_log_dir}/${log_file}_huawei_${index}_diskerr_error.log
                fi
            done < ${log_dir}/${log_file}_huawei_${index}_diskerr.log
        done
    fi

    if [[ ! -z ${pmc_num} ]]; then
        local index1
        for ((index1=1;index1<=$pmc_num;index1++))
        do
            ${pmc_tool} GETCONFIG $index1 > ${log_dir}/${log_file}_pmc_${index1}_all.log
            grep "Errors" ${log_dir}/${log_file}_pmc_${index1}_all.log >> ${log_dir}/${log_file}_pmc_${index1}_diskerr.log
            while read line;
            do
                local error_count=$(echo $(echo $line |awk -F':' '{print $NF}'))
                if [[ ${error_count} -ne 0 ]]; then
                    echo "$line" >> ${error_log_dir}/${log_file}_pmc_${index}_diskerr_error.log
                fi
            done < ${log_dir}/${log_file}_pmc_${index1}_diskerr.log
        done
    fi

    ls ${error_log_dir}/${log_file}_broadcom*error.log > /dev/null 2>&1
    local broadcom_flag=$?
    ls ${error_log_dir}/${log_file}_huawei*error.log > /dev/null 2>&1
    local huawei_flag=$?
    ls ${error_log_dir}/${log_file}_pmc*error.log > /dev/null 2>&1
    local pmc_flag=$?

    if [[ ${broadcom_flag} -ne 0 ]] && [[ ${pmc_flag} -ne 0 ]] && [[ ${huawei_flag} -ne 0 ]]; then
        white_color "[raid info]"
        green_color "[PASS]"
    else
        white_color "[raid info]"
        red_color "[FAIL]" "[${log_file}_broadcom/pmc/huawei]"
    fi
}

function eth_info_check() {
    # check ethernet information by ethtool
    local log_dir=$1"/7.ETH_info_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    command -v ifconfig > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        local network_port=$(ifconfig -a|grep flags|awk -F ":" '{print $1}' | sort | egrep -v 'ib|inet6|lo|bond|virbr0*')
        local eth_name
        for eth_name in $network_port
        do
            local eth_mac
            eth_mac=$(ifconfig -a ${eth_name} | grep -i "hwaddr" | awk '{print $NF}')
            if [ -z "$eth_mac" ]; then
                eth_mac=$(ifconfig -a ${eth_name} | grep -i ether | awk '{print $2}')
            fi
            if [ -z "$eth_mac" ]; then 
                eth_mac="Null"
            fi
            local eth_speed=$(ethtool ${eth_name} 2>/dev/null | grep "Speed" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_link=$(ethtool ${eth_name} 2>/dev/null | grep "Link detected" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_duplex=$(ethtool ${eth_name} 2>/dev/null | grep "Duplex" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_bus=$(ethtool -i ${eth_name} | grep bus-info | awk '{print $2}')
            local eth_driver_name=$(ethtool -i ${eth_name} | grep driver| awk '{print $2}')
            local eth_driver_version=$(ethtool -i ${eth_name} | grep "^version" | awk '{print $2}')
            local eth_firmware_version=$(ethtool -i ${eth_name} | grep -i firmware-version | awk -F':' '{print $NF}')

            echo -e "Port Name:${eth_name}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Link status:${eth_link}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Duplex mode:${eth_duplex}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Bus info:${eth_bus}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Driver Name:${eth_driver_name}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Driver Version:${eth_driver_version}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Firmware Version:${eth_firmware_version}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "" >> ${log_dir}/${log_file}_eth_info.log
        done
    else
        local network_port=$(ip ad |awk '/state/ {print $2}'| sed 's/://' | sort | egrep -v 'ib|inet6|lo|bond|virbr0*')
        local eth_name
        for eth_name in $network_port
        do
            local eth_mac
            eth_mac=$(ip link show ${eth_name} |awk '/link/ {print $2}')
            if [ -z "$eth_mac" ]; then
                eth_mac=$(ip link show ${eth_name} |awk '/ether/ {print $2}')
            fi
            if [ -z "$eth_mac" ]; then 
                eth_mac="Null"
            fi
            local eth_speed=$(ethtool ${eth_name} 2>/dev/null | grep "Speed" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_link=$(ethtool ${eth_name} 2>/dev/null | grep "Link detected" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_duplex=$(ethtool ${eth_name} 2>/dev/null | grep "Duplex" | cut -d: -f2 | sed 's/^[ \t]*//')
            local eth_bus=$(ethtool -i ${eth_name} | grep bus-info | awk '{print $2}')
            local eth_driver_name=$(ethtool -i ${eth_name} | grep driver| awk '{print $2}')
            local eth_driver_version=$(ethtool -i ${eth_name} | grep "^version" | awk '{print $2}')
            local eth_firmware_version=$(ethtool -i ${eth_name} | grep -i firmware-version | awk -F':' '{print $NF}')

            echo -e "Port Name:${eth_name}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Link status:${eth_link}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Duplex mode:${eth_duplex}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Bus info:${eth_bus}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Driver Name:${eth_driver_name}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Driver Version:${eth_driver_version}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "Firmware Version:${eth_firmware_version}" >> ${log_dir}/${log_file}_eth_info.log
            echo -e "" >> ${log_dir}/${log_file}_eth_info.log
        done
    fi

    if [[ ${log_file} -ne 1 ]]; then
        local first_eth=$(ls ${log_dir} |grep -E "^1_.*")
        local first_count=$(cat ${log_dir}/${first_eth} |grep Port |wc -l)
        local current_count=$(cat ${log_dir}/${log_file}_eth_info.log |grep Port |wc -l)
        if [[ ${first_count} -ne ${current_count} ]];then
            touch /tmp/nic_stop_flag
        fi
        if [[ ! -z $first_eth ]]; then
            local diff_eth=$(diff ${log_dir}/${first_eth} ${log_dir}/${log_file}_eth_info.log)
            if [[ ! -z ${diff_eth} ]]; then
                echo "${diff_eth}" >> ${error_log_dir}/${log_file}_eth_info_error.log
            fi
        fi
    fi
    if [[ -f ${error_log_dir}/${log_file}_eth_info_error.log ]]; then
        white_color "[eth info]"
        red_color "[FAIL]" "[${log_file}_eth_info_error.log]"
    else
        white_color "[eth info]"
        green_color "[PASS]"
    fi
}

function nic_info_check() {
    # check nic information by lspci -vv if Speed and Width
    local log_dir=$1"/8.NIC_info_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    local nic_busid=($(lspci | grep -i ethernet |awk '{print $1}'))
    local bus_id
    for bus_id in "${nic_busid[@]}"
    do
        local nic_cap_speed=$(lspci -s ${bus_id} -vv | grep "LnkCap:" |sed -n 's/.*Speed\(.*\),.*Width\(.*\), ASPM .*/\1/p')
        local nic_cap_width=$(lspci -s ${bus_id} -vv | grep "LnkCap:" |sed -n 's/.*Speed\(.*\),.*Width\(.*\), ASPM .*/\2/p')
        local nic_sta_speed=$(lspci -s ${bus_id} -vv |grep -E "(LnkSta:)" |sed -n 's/.*Speed\(.*\),.*Width\(.*\)/\1/p')
        local nic_sta_width=$(lspci -s ${bus_id} -vv |grep -E "(LnkSta:)" |sed -n 's/.*Speed\(.*\),.*Width\(.*\)/\2/p')

        echo -e "Bus ID: ${bus_id}" >> ${log_dir}/${log_file}_nic_info.log
        echo -e "LnkCap Speed:${nic_cap_speed}" >> ${log_dir}/${log_file}_nic_info.log
        echo -e "LnkSta Speed:${nic_sta_speed}" >> ${log_dir}/${log_file}_nic_info.log
        echo -e "LnkCap Width:${nic_cap_width}" >> ${log_dir}/${log_file}_nic_info.log
        echo -e "LnkSta Width:${nic_sta_width}" >> ${log_dir}/${log_file}_nic_info.log
        echo -e "" >> ${log_dir}/${log_file}_nic_info.log
    done
    if [[ ${log_file} -ne 1 ]]; then
        local first_nic=$(ls ${log_dir} |grep -E "^1_.*")
        if [[ ! -z $first_nic ]]; then
            local diff_nic=$(diff ${log_dir}/${first_nic} ${log_dir}/${log_file}_nic_info.log)
            if [[ ! -z ${diff_nic} ]]; then
                cp -f ${log_dir}/${log_file}_nic_info.log ${error_log_dir}/${log_file}_nic_info_error.log
            fi
        fi
    fi
    if [[ -f ${error_log_dir}/${log_file}_nic_info_error.log ]]; then
        white_color "[nic info]"
        red_color "[FAIL]" "[${log_file}_nic_info_error.log]"
    else
        white_color "[nic info]"
        green_color "[PASS]"
    fi
}

function pcie_info_check() {
    # check pcie information by lspci -vv
    local log_dir=$1"/9.PCIE_info_log"
    local log_file=$2
    local error_log_dir=$1"/error_log"
    if [[ ! -d ${log_dir} ]]; then
        mkdir -p ${log_dir}
    fi
    if [[ ! -d ${error_log_dir} ]]; then
        mkdir -p ${error_log_dir}
    fi
    # ignore HeaderLog and Interrupt otherwise display many errors.
    lspci -vv |grep -v "HeaderLog" |grep -v "Interrupt:" |grep -v "Address:" |grep -v "AERCap" > ${log_dir}/${log_file}_pcie_device.log
    if [[ ${log_file} -ne 1 ]]; then
        local first_pcie=$(ls ${log_dir} |grep -E "^1_.*")
        if [[ ! -z $first_pcie ]]; then
            # local diff_pcie=$(diff ${log_dir}/${first_pcie} ${log_dir}/${log_file}_pcie_device.log)
            local diff_pcie=$(diff -I "Current De-emphasis Level" ${log_dir}/${first_pcie} ${log_dir}/${log_file}_pcie_device.log)
            if [[ ! -z ${diff_pcie} ]]; then
                echo "${diff_pcie}" > ${error_log_dir}/${log_file}_pcie_device_error.log
            fi
        fi
    fi
    if [[ -f ${error_log_dir}/${log_file}_pcie_device_error.log ]]; then
        white_color "[pcie device]"
        red_color "[FAIL]" "[${log_file}_pcie_device_error.log]"
    else
        white_color "[pcie device]"
        green_color "[PASS]"
    fi
}

function usage() {
    echo $"
Usage: $0 -m [OPTION]...

   -h       Print this help and exit
   -m       Select mode [cycle|stress|check]
   -p       Log file prefix, use loops when running power cycle test
   -d       Log absolute path, default path is /home/root

 Examples:
   Run system information check:
   $0 -m check
   Log will save at /home/root/{Product Serial}/

 This script will be automatically called by ctyun_stress_launch and ctyun_cycle_launch!

    "
    exit 0
}

# main entry
product_serial=$(dmidecode -t1 |grep "Serial Number" |awk -F ':' '{print $2}'|sed s/[[:space:]]//g)
case $# in
    0|1)
        usage
        exit 1
        ;;
    2)
        if [[ "$1" == "-h" ]]; then
            usage
        elif [[ "$1" == "-m" ]]; then
            if [[ $2 != "cycle" ]] && [[ $2 != "stress" ]] && [[ $2 != "check" ]]; then
                usage
                exit 1
            fi
            if [[ $2 == "cycle" ]]; then
                echo -e "Invalid parameters, -m cycle must combine with -p"
                exit 2
            elif [[ $2 == "stress" ]]; then
                CHECK_PREFIX="stress"
                HOME_DIR="/home/root/${product_serial}/stress_test"
            else
                CHECK_PREFIX="check"
                HOME_DIR="/home/root/${product_serial}/system_check"
            fi
        else
            usage
            exit 1
        fi
        ;;
    *)
        while getopts "m:p:d:f" option_arg;do
        case $option_arg in
            m)
                if [[ $OPTARG != "cycle" ]] && [[ $OPTARG != "stress" ]] && [[ $OPTARG != "check" ]]; then
                    usage
                    exit 1
                fi
                if [[ $OPTARG == "stress" ]]; then
                    CHECK_PREFIX="stress"
                    HOME_DIR="/home/root/${product_serial}/stress_test"
                elif [[ $OPTARG == "check" ]]; then
                    CHECK_PREFIX="check"
                    HOME_DIR="/home/root/${product_serial}/system_check"
                else
                    HOME_DIR="/home/root/${product_serial}/cycle_test"
                fi
                ;;
            p)
                CHECK_PREFIX=$OPTARG
                ;;
            d)  
                if [[ -z $(echo $OPTARG |awk -F'/' '{print $NF}') ]];then
                    HOME_DIR=${OPTARG}system_check
                else
                    HOME_DIR=${OPTARG}/system_check
                fi
                ;;
            ?)
                usage
                exit 1
                ;;
        esac
        done
    ;;
esac

if [[ ${CHECK_PREFIX} == "check" ]]; then
    if [[ -d ${HOME_DIR} ]]; then
        rm -rf ${HOME_DIR}
    fi
else
    if [[ ! -d ${HOME_DIR} ]]; then
        mkdir -p ${HOME_DIR}
    fi
fi

# show system check results
echo -e "---------------- System Check ---------------- "
system_log_check ${HOME_DIR} ${CHECK_PREFIX}
bmc_sdr_check ${HOME_DIR} ${CHECK_PREFIX}
bmc_sel_check ${HOME_DIR} ${CHECK_PREFIX}
disk_info_check ${HOME_DIR} ${CHECK_PREFIX}
raid_info_check ${HOME_DIR} ${CHECK_PREFIX}
eth_info_check ${HOME_DIR} ${CHECK_PREFIX}
nic_info_check ${HOME_DIR} ${CHECK_PREFIX}
pcie_info_check ${HOME_DIR} ${CHECK_PREFIX}

if [[ ${CHECK_PREFIX} == "check" ]]; then
    tar -zcf ${product_serial}-system-check-logs.tar.gz -C $(dirname ${HOME_DIR}) system_check
fi