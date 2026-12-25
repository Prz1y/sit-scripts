#!/bin/bash

TOOL_VERSION="1.8"
CYCLE_SCRIPT="ctyun_cycle_launch.sh"
SYSTEM_INFO="ctyun_system_info.sh"
SYSTEM_CHECK="ctyun_system_check.sh"
# 记录密码卡测试开关，供循环入口和重启恢复流程使用。
CYCLE_ENCCARD=false
CUR_DIR=$(cd "$(dirname "$0")";pwd)

product_serial=$(dmidecode -t1 |grep "Serial Number" |awk -F ':' '{print $2}'|sed s/[[:space:]]//g)
home_dir="/home/root/"${product_serial}/cycle_test
cycle_log=${home_dir}/cycle_info.log
mem_stress_log=${home_dir}/mem_stress.log
disk_stress_log=${home_dir}/disk_stress.log
loop_log=${home_dir}/loop_count.log
sysinfo_dir=${home_dir}"/1.System_info"
init_path="/etc/profile"

trap 'stop_process' SIGINT

function stop_process() {
    ps -ef |grep memtester |grep -v grep |awk '{print $2}' |xargs kill -9 > /dev/null 2>&1
    ps -ef |grep "stress" |grep -v grep |awk '{print $2}' |xargs kill -9 > /dev/null 2>&1
    ps -ef |grep "fio" |grep -v grep |awk '{print $2}' |xargs kill -9 > /dev/null 2>&1
    rm -rf .main
    exit 1
}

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

function check_dep() {

    echo -e "Checking dependencies...\n"
    
    command_list=(
        [0]="-dmidecode" \
        [1]="-ipmitool\t" \
        [2]="-smartctl\t" \
        [3]="-nvme\t\t" \
        [4]="-storcli\t" \
        [5]="-arcconf\t" \
        [6]="-ethtool\t" \
        [7]="-stress\t\t" \
        [8]="-memtester" \
        [9]="-fio\t\t" \
        [10]="-iostat\t\t" \
        [11]="-tar\t\t" \
        [12]="-hiraidadm\t" \
    )

    check_list=(
        [0]="command -v dmidecode"
        [1]="command -v ipmitool"
        [2]="command -v smartctl"
        [3]="command -v nvme"
        [4]="test -f /opt/MegaRAID/storcli/storcli64"
        [5]="command -v arcconf"
        [6]="command -v ethtool"
        [7]="command -v stress"
        [8]="command -v memtester"
        [9]="command -v fio"
        [10]="command -v iostat"
        [11]="command -v tar"
        [12]="test -f /opt/hiraidadm/hiraidadm"
    )

    solve_list=(
        [0]="yum install dmidecode"
        [1]="yum install ipmitool"
        [2]="yum install smartmontools"
        [3]="yum install nvme-cli"
        [4]="rpm -ivh storcli*.rpm"
        [5]="compile arcconf to /usr/bin"
        [6]="yum install ethtool"
        [7]="yum install stress"
        [8]="compile memtester to /usr/bin"
        [9]="yum install fio"
        [10]="yum install sysstat"
        [11]="yum install tar"
        [12]="copy hiraidadm to /opt/hiraidadm/hiraidadm"
    )
    local installed_count=0
    local noinstalled_count=0
    local index
    for ((index=0; index<${#command_list[@]}; index++));do
        if [[ ${index} -eq 3 ]];then
            lspci |grep "Non-Volatile memory controller" > /dev/null 2>&1
            if [[ $? -ne 0 ]]; then
                continue
            fi
        fi
        if [[ ${index} -eq 4 ]];then
            lspci |grep -i broadcom |grep -v "Eth" > /dev/null 2>&1
            if [[ $? -ne 0 ]]; then
                continue
            fi
        fi
        if [[ ${index} -eq 5 ]];then
            lspci |grep "Adaptec Smart Storage" > /dev/null 2>&1
            if [[ $? -ne 0 ]]; then
                continue
            fi
        fi
        if [[ ${index} -eq 7 ]] || [[ ${index} -eq 8 ]];then
            if [[ $CYCLE_MEM == false ]];then
                continue
            fi
        fi
        if [[ ${index} -eq 9 ]] || [[ ${index} -eq 10 ]];then
            if [[ $CYCLE_DISK == false ]]; then
                continue
            fi
        fi
        if [[ ${index} -eq 12 ]];then
            lspci |grep "RAID bus controller" |grep "Huawei" > /dev/null 2>&1
            if [[ $? -ne 0 ]]; then
                continue
            fi
        fi
        ${check_list[$index]} > /dev/null 2>&1
        if [[ $? -ne 0 ]]; then
            white_color ${command_list[$index]}
            red_color "[FAIL]" ${solve_list[$index]}
            ((noinstalled_count++)) 
        else
            white_color ${command_list[$index]}
            green_color "[PASS]"
            ((installed_count++))
        fi
        sleep 0.1
    done
    echo -e "\nPackage check results: ${installed_count} installed, ${noinstalled_count} not installed\n"
    if [[ ${noinstalled_count} -ne 0 ]]; then
        return 1
    else
        return 0
    fi
}

function init_env() {
    # create test log directory
    local home_dir=$1
    if [[ ! -d $home_dir ]]; then
        mkdir -p $home_dir
    else
        rm -rf $home_dir
        mkdir -p $home_dir
    fi
    if [[ ${CYCLE_ENCCARD} == true ]]; then
        touch "${home_dir}/.enccard_enabled"
    fi

    # clear BMC SEL and OS system logs
    ipmitool sel clear > /dev/null 2>&1
    if [[ -f /var/log/messages ]]; then
        echo "" > /var/log/messages 2>/dev/null || true
    elif [[ -f /var/log/syslog ]]; then
        echo "" > /var/log/syslog 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl --rotate >/dev/null 2>&1 || true
    fi
    if [[ ${CYCLE_ENCCARD} != true ]]; then
        dmesg -c > /dev/null 2>&1
    fi
}

# set auto login for root user
function auto_login() {
    local service_path="/usr/lib/systemd/system/getty@.service"
    local target_path="/etc/systemd/system/getty.target.wants/getty@tty1.service"
    if [[ ! -f ${service_path} ]]; then
        echo -e "Cannot set auto login, exit..."
        exit 1
    fi
    local auto_flag=$(grep -i "autologin" ${service_path})
    if [[ -z ${auto_flag} ]];then
        if [[ -f ${target_path} ]]; then
            # Delete getty@tty1.service, use systemctl enable to generate
            rm -rf ${target_path}
        fi
        sed -i 's/--noclear/--autologin root &/' ${service_path}
        sed -i 's/-p --/-p -f --/g' ${service_path}
        systemctl enable getty@tty1.service > /dev/null 2>&1
    fi
}

# backup /etc/rc.d/rc.local
function backup_init() {
    if [[ -f ${init_path} ]]; then
        if [[ ! -f ${init_path}.bak ]]; then
            cp ${init_path} ${init_path}.bak
        fi
        sync
    fi
}

# remove rc.local and restore 
function restore_init() {
    if [[ -f ${init_path}.bak ]]; then
        rm -f ${init_path}
        cp ${init_path}.bak ${init_path}
        rm -f ${init_path}.bak 
        sync
    fi
}

# set auto run script at /etc/profile, not use /etc/rc.d/rc.local
# 将当前测试参数写入 tty1 恢复命令，供重启后继续执行。
function auto_open() {
    local enccard_arg=false
    if [[ ${CYCLE_ENCCARD} == true ]] || [[ -f ${home_dir}/.enccard_enabled ]]; then
        enccard_arg=true
    fi
    echo 'temp=`tty |grep tty1 |wc -l`' >> ${init_path}
    echo 'if [[ $temp -eq 1 ]];then' >> ${init_path}
    echo "cd $CUR_DIR" >> ${init_path}
    echo "./$CYCLE_SCRIPT $CYCLE_MODE $CYCLE_LOOP cycle $CYCLE_DISK $CYCLE_MEM ${DEBUG_MODE:-false} $enccard_arg" >> ${init_path}
    echo "fi" >> ${init_path}
}

function usage() {
    echo $"Syntax: ./${CYCLE_SCRIPT} [--power=ac|dc|reboot] [--loop=N] [--flag=run] [--disk=sda,nvme0n1] [--mem] [--enccard]"

    exit 0
}

function print_version() {
    echo $"${CYCLE_SCRIPT}: version ${TOOL_VERSION}"

    exit 0
}

function commandline_help() {
    echo $"
Usage: ./${CYCLE_SCRIPT} [OPTION]...

   -?,--help              Print this help and exit
      --usage             Give a short usage message
   -V,--version           Print version information and exit

   -p,--power=NAME        Perform server power cycle test(ac|dc|reboot)
   -l,--loop=N            Power cycle N loops
   --flag=run             Define power cycle flag
   -m,--mem               Perform cpu and memory stress before power cycle
   --disk=NAME1,NAME2     Perform disk stress before power cycle
   --disk=all             Stress all disks without partitions
   --enccard              Run card test after reboot; retain per-boot dmesg
   -d,--debug=DEBUG       Stop running script if any errors(disk|nic)

 Examples:
   Run DC cycle test 500 loops with sda and sdb I/O:
   ./${CYCLE_SCRIPT} --power=dc --loop=500 --flag=run --disk=sda,sdb
   Run DC cycle test 500 loops with disk I/O and crypto-card performance test:
   ./${CYCLE_SCRIPT} --power=dc --loop=500 --flag=run --disk=sda,sdb --enccard
   Run DC cycle test 500 loops with CPU & Memory stress:
   ./${CYCLE_SCRIPT} --power=dc --loop=500 --flag=run --mem
   Run DC cycle test 500 loops with CPU & Memory & Disk stress:
   ./${CYCLE_SCRIPT} --power=dc --loop=500 --flag=run --mem --disk=all
   Run DC cycle test to reproduce disk offline bug:
   ./${CYCLE_SCRIPT} --power=dc --loop=500 --flag=run --debug=disk
   Run Warmboot test 500 loops without any stress:
   ./${CYCLE_SCRIPT} --power=reboot --loop=500 --flag=run
   Run AC cycle test 500 loops without any stress(AC mode only perform power off):
   ./${CYCLE_SCRIPT} --power=ac --loop=500 --flag=run

 Log will save at /home/root/{Product Serial}/

    "
    exit 0
}

function run_cpu() {
    local core_count=$(grep -c processor /proc/cpuinfo)
    stress --cpu ${core_count} --timeout 1200 >/dev/null 2>&1 &
}

function run_memory() {
    local mem_size=$(grep MemFree /proc/meminfo | tr -s [:blank:] | cut -d " " -f 2)
    local mem_cache=$(grep Cached /proc/meminfo | tr -s [:blank:] | cut -d " " -f 2 | grep "" -m1)
    local mem_run=$(echo "($mem_size / 1024 + $mem_cache / 1024 )*0.9"|bc )
    memtester $(echo $mem_run |awk -F'.' '{print $1}') >/dev/null 2>&1 &
}

function run_disk() {
    local offset_values=(128 256 512 1024)
    local offset_index=$((RANDOM % ${#offset_values[@]}))
    local offset_disk=${offset_values[$offset_index]}"m"
    if [[ ${CYCLE_DISK} == "all" ]]; then
        for drive in $(ls /dev/[h\|s]d*|grep -v [0-9]$|sed 's/\/dev\///' ; ls /dev/nvme*n* 2>/dev/null |grep -v /dev/nvme.*p.* |sed 's/\/dev\///')
        do
            if [ ! -z $(echo $drive|grep nvme) ];then
                local total_partitions=$(grep -c "${drive}p[0-9]" /proc/partitions)
            else
                local total_partitions=$(grep -c "${drive}[0-9]" /proc/partitions)
            fi
            if [[ $total_partitions -eq 0 ]]; then
                fio -filename=/dev/$drive -direct=1 -randrepeat=0 -rw=randrw -rwmixwrite=90 -bs=1m --time_based -runtime=1200 -group_reporting -name=test --offset=${offset_disk} >/dev/null 2>&1 &
            fi
        done
    else
        local disk_array=(${CYCLE_DISK//,/ })
        for drive in "${disk_array[@]}" 
        do
            if [ ! -z $(echo $drive|grep nvme) ];then
                local total_partitions=$(grep -c "${drive}p[0-9]" /proc/partitions)
            else
                local total_partitions=$(grep -c "${drive}[0-9]" /proc/partitions)
            fi
            if [[ $total_partitions -eq 0 ]]; then
                fio -filename=/dev/$drive -direct=1 -randrepeat=0 -rw=randrw -rwmixwrite=90 -bs=1m --time_based -runtime=1200 -group_reporting -name=test --offset=${offset_disk} >/dev/null 2>&1 &
            fi
        done
    fi
}

# 运行单项密码卡性能测试，并记录命令、输出和退出码。
function run_enccard_case() {
    local perf_log=$1
    local case_name=$2
    shift 2
    printf '[%s] CASE=%s CMD=/usr/local/bin/bench' "$(date "+%F %T")" "$case_name" >> "$perf_log"
    printf ' %q' "$@" >> "$perf_log"
    echo "" >> "$perf_log"
    /usr/local/bin/bench "$@" >> "$perf_log" 2>&1
    local case_rc=$?
    echo "CASE_EXIT=${case_rc}" >> "$perf_log"
    return $case_rc
}

# 按已完成的重启圈数保存密码卡日志和性能结果。
function run_enccard_perf() {
    local reboot_no=$1
    local check_prefix=$2
    local loop_dir
    printf -v loop_dir 'loop_%04d' "$reboot_no"
    local result_dir=${home_dir}/enccard/${loop_dir}
    local perf_log=${result_dir}/performance.log
    local dmesg_log=${result_dir}/dmesg.log
    local dmesg_source=${home_dir}/2.System_log/${check_prefix}_dmesg.log
    local load_script=${CUR_DIR}/enccard_load.sh
    local boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    local failed=0

    if ! mkdir -p "$result_dir"; then
        echo "ENCCARD_RESULT_DIR_FAILED=${result_dir}" |tee -a "$cycle_log"
        return 0
    fi
    if ! touch "$perf_log"; then
        echo "ENCCARD_PERF_LOG_WRITE_FAILED=${perf_log}" |tee -a "$cycle_log"
        return 0
    fi
    {
        echo "===== ENCCARD START $(date "+%F %T") ====="
        echo "COMPLETED_REBOOTS=${reboot_no}"
        echo "SYSTEM_CHECK_PREFIX=${check_prefix}"
        echo "BOOT_ID=${boot_id}"
    } >> "$perf_log"

    # 优先归档系统检查保存的 dmesg；缺失时读取当前内核日志。
    if [[ ! -f "$dmesg_log" ]]; then
        {
            echo "DMESG_SOURCE=${dmesg_source}"
            if [[ -s "$dmesg_source" ]]; then
                cat "$dmesg_source"
            else
                echo "DMESG_SOURCE_EMPTY_OR_MISSING=true"
                dmesg
            fi
        } > "$dmesg_log" 2>&1
    fi

    if [[ ! -x /usr/local/bin/bench ]]; then
        echo "ENCCARD_STATUS=SKIP REASON=BENCH_MISSING" >> "$perf_log"
        return 0
    fi
    # 设备节点尚未出现时加载驱动，并等待设备就绪。
    if [[ ! -c /dev/qcsm0 ]]; then
        if [[ -f "$load_script" ]]; then
            echo "CARD_DRIVER_LOAD=START SCRIPT=${load_script}" >> "$perf_log"
            bash "$load_script" >> "$perf_log" 2>&1
            local load_rc=$?
            echo "CARD_DRIVER_LOAD_EXIT=${load_rc}" >> "$perf_log"
            for ((wait_s=0; wait_s<15; wait_s++)); do
                [[ -c /dev/qcsm0 ]] && break
                sleep 1
            done
            if [[ -f "$dmesg_log" ]]; then
                echo "===== POST_DRIVER_LOAD_DMESG =====" >> "$dmesg_log"
                dmesg >> "$dmesg_log" 2>&1
            fi
        else
            echo "ENCCARD_STATUS=SKIP REASON=DRIVER_LOADER_MISSING" >> "$perf_log"
        fi
    fi
    if [[ ! -c /dev/qcsm0 ]]; then
        echo "ENCCARD_STATUS=SKIP REASON=DEVICE_NOT_READY_AFTER_LOAD" >> "$perf_log"
        return 0
    fi
    if pgrep -x bench > /dev/null 2>&1; then
        echo "ENCCARD_STATUS=SKIP REASON=BENCH_ALREADY_ACTIVE" >> "$perf_log"
        return 0
    fi
    if command -v fuser > /dev/null 2>&1 && fuser -s /dev/qcsm0; then
        echo "ENCCARD_STATUS=SKIP REASON=DEVICE_BUSY" >> "$perf_log"
        return 0
    fi

    # 依次运行十项性能项目；单项失败会记录下来并继续后续项目。
    run_enccard_case "$perf_log" SM2_SIGN -T sm2-sign -t 28 -w 10 -m 32 || failed=1
    run_enccard_case "$perf_log" SM2_VERIFY -T sm2-verify -t 28 -w 10 -m 32 || failed=1
    run_enccard_case "$perf_log" SM2_ENC -T sm2-enc -t 28 -w 10 -m 32 || failed=1
    run_enccard_case "$perf_log" SM2_DEC -T sm2-dec -t 28 -w 10 -m 32 || failed=1
    run_enccard_case "$perf_log" SM2_GEN -T sm2-gen -t 56 -w 10 -m 32 || failed=1
    run_enccard_case "$perf_log" SM3_HASH -T sm3-hash -t 56 -w 10 -m 4096 || failed=1
    run_enccard_case "$perf_log" SM4_ECB_ENC -T sm4-ecb-enc -t 128 -w 10 -m 4096 || failed=1
    run_enccard_case "$perf_log" SM4_ECB_DEC -T sm4-ecb-dec -t 128 -w 10 -m 4096 || failed=1
    run_enccard_case "$perf_log" SM4_CBC_ENC -T sm4-cbc-enc -t 128 -w 10 -m 4096 || failed=1
    run_enccard_case "$perf_log" SM4_CBC_DEC -T sm4-cbc-dec -t 128 -w 10 -m 4096 || failed=1

    echo "ENCCARD_STATUS=COMPLETE" >> "$perf_log"
    echo "ENCCARD_CASES_FAILED=${failed}" >> "$perf_log"
    echo "===== ENCCARD END $(date "+%F %T") =====" >> "$perf_log"
    return 0
}

# 循环结束时核对每圈日志文件和性能项目记录是否齐全。
function audit_enccard_results() {
    local expected_loops=$1
    local audit_failed=0
    local loop_no loop_dir result_dir perf_log dmesg_log result_files case_count status_count

    echo "ENCCARD_AUDIT_START EXPECTED_LOOPS=${expected_loops}" |tee -a "$cycle_log"
    for ((loop_no=1; loop_no<=expected_loops; loop_no++)); do
        printf -v loop_dir 'loop_%04d' "$loop_no"
        result_dir=${home_dir}/enccard/${loop_dir}
        perf_log=${result_dir}/performance.log
        dmesg_log=${result_dir}/dmesg.log

        if [[ ! -s "$perf_log" || ! -s "$dmesg_log" ]]; then
            echo "ENCCARD_AUDIT_MISSING loop=${loop_dir} performance=$([[ -s "$perf_log" ]] && echo present || echo missing) dmesg=$([[ -s "$dmesg_log" ]] && echo present || echo missing)" |tee -a "$cycle_log"
            audit_failed=1
        fi

        if [[ -d "$result_dir" ]]; then
            result_files=$(find "$result_dir" -maxdepth 1 -type f |wc -l)
            if [[ "$result_files" -ne 2 ]]; then
                echo "ENCCARD_AUDIT_FILE_COUNT loop=${loop_dir} expected=2 actual=${result_files}" |tee -a "$cycle_log"
                audit_failed=1
            fi
        fi

        if [[ -s "$perf_log" ]]; then
            case_count=$(grep -c '^CASE_EXIT=' "$perf_log" 2>/dev/null || true)
            status_count=$(grep -c '^ENCCARD_STATUS=COMPLETE$' "$perf_log" 2>/dev/null || true)
            if [[ "$case_count" -ne 10 || "$status_count" -ne 1 ]]; then
                echo "ENCCARD_AUDIT_INCOMPLETE loop=${loop_dir} cases=${case_count}/10 complete_status=${status_count}/1" |tee -a "$cycle_log"
                audit_failed=1
            fi
        fi
    done

    if [[ "$audit_failed" -eq 0 ]]; then
        echo "ENCCARD_AUDIT=PASS EXPECTED_LOOPS=${expected_loops}" |tee -a "$cycle_log"
        return 0
    fi
    echo "ENCCARD_AUDIT=FAIL EXPECTED_LOOPS=${expected_loops}" |tee -a "$cycle_log"
    return 1
}

function monitor_usage(){
    # print server cpu/memory usage
    local cpu_usage=`top -b -n 1 | grep Cpu | awk '{print $2}' | cut -f 1 -d "%"`
    local mem_usage=$(free | grep Mem | awk '{printf("%.2f"), $3/$2*100}')
    printf "\r%03d CPU usage(percent): $cpu_usage Memory usage(percent): $mem_usage" $(expr $1 - $2)
    # record last usage
    if [[ $1 -le $2 ]];then
        echo -e "`date "+%F %T"`:CPU Memory Stress Loops $loop Finish"  >> $mem_stress_log
        echo -e "CPU usage(percent): $cpu_usage Memory usage(percent): $mem_usage\n" >> $mem_stress_log
    fi
}

function monitor_disk(){
    # print server io usage
    local disk_usage=""
    if [[ ${CYCLE_DISK} == "all" ]]; then
        for drive in $(ls /dev/[h\|s]d*|grep -v [0-9]$|sed 's/\/dev\///' ; ls /dev/nvme*n* 2>/dev/null |grep -v /dev/nvme.*p.* |sed 's/\/dev\///')
        do
            local disk_usage=$drive": rkB/s-"$(iostat -x |grep $drive |awk '{print $3}')" wkB/s-"$(iostat -x |grep $drive |awk '{print $9}')"\n"${disk_usage}
        done
    else
        local disk_array=(${CYCLE_DISK//,/ })
        for drive in "${disk_array[@]}"
        do
            local disk_usage=$drive": rkB/s-"$(iostat -x |grep $drive |awk '{print $3}')" wkB/s-"$(iostat -x |grep $drive |awk '{print $9}')"\n"${disk_usage}
        done
    fi
    printf "\r%03d Disk usage:\n$disk_usage" $(expr $1 - $2)
    if [[ $1 -le $2 ]];then
        echo -e "`date "+%F %T"`:Disk Stress Loops $loop Finish"  >> $disk_stress_log
        echo -e "Disk usage: $disk_usage\n" >> $disk_stress_log
    fi
}

# main entry for script
test -f .main

if [[ $? -eq 0 ]]; then
    CYCLE_MODE=$1
    CYCLE_LOOP=$2
    CYCLE_FLAG=$3
    CYCLE_DISK=$4
    CYCLE_MEM=$5
    # 恢复启动时读取第七个参数，接续密码卡测试开关。
    CYCLE_ENCCARD=${7:-false}
	DEBUG_MODE=$6
    if [ -z $CYCLE_MODE ] || [ -z $CYCLE_LOOP ] || [ -z $CYCLE_FLAG ];then
        usage
    fi
else
    # run this script as root
    if [[ $UID -ne 0 ]]; then
        echo "Run this script as root (sudo su)"
        exit 1
    fi

    CYCLE_MEM=false
    CYCLE_DISK=false
    # 记录密码卡测试开关，供循环入口和重启恢复流程使用。
    CYCLE_ENCCARD=false

    if [[ $# -eq 0 ]];then
        commandline_help
    fi

    while test $# -gt 0; do
        case "$1" in
        -\? | --h | --he | --hel | --help)
            commandline_help
            ;;
        --us | --usa | --usag | --usage)
            usage
            ;;
        -V | --ver | --version)
            print_version
            ;;
        -p)
            if test $# -eq 1; then
                usage
            fi
            shift
            mode=$1
            if [[ $mode =~ "dc" ]]; then
                CYCLE_MODE="DC_Cycle"
            elif [[ $mode =~ "reboot" ]];then
                CYCLE_MODE="Warmboot"
            elif [[ $mode =~ "ac" ]];then
                CYCLE_MODE="AC_Cycle"
            else
                usage
            fi 
            shift
            ;;
        --power=*)
            mode=${1##*=}
            shift
            if [[ $mode =~ "dc" ]]; then
                CYCLE_MODE="DC_Cycle"
            elif [[ $mode =~ "reboot" ]];then
                CYCLE_MODE="Warmboot"
            elif [[ $mode =~ "ac" ]];then
                CYCLE_MODE="AC_Cycle"
            else
                usage
            fi 
            ;;
        -l)
            shift
            CYCLE_LOOP=$1
            expr $CYCLE_LOOP + 1 > /dev/null 2>&1
            if [ $? -ne 0 ];then
                echo "Invalid format: -l ${CYCLE_LOOP}"
                exit 1
            fi
            ;;
        --loop=*)
            CYCLE_LOOP=${1##*=}
            expr $CYCLE_LOOP + 1 > /dev/null 2>&1
            if [ $? -ne 0 ];then
                echo "Invalid format: --loop=${CYCLE_LOOP}"
                exit 1
            fi
            shift
            ;;
        -d)
            if test $# -eq 1; then
                usage
            fi
            shift
            debug=$1
            if [[ $debug =~ "nic" ]]; then
                DEBUG_MODE="NIC"
            elif [[ $debug =~ "disk" ]];then
                DEBUG_MODE="DISK"
            else
                usage
            fi 
            shift
            ;;
        --debug=*)
            debug=${1##*=}
            shift
            if [[ $debug =~ "nic" ]]; then
                DEBUG_MODE="NIC"
            elif [[ $debug =~ "disk" ]];then
                DEBUG_MODE="DISK"
            else
                usage
            fi 
            ;;
        --flag=*)
            CYCLE_FLAG=${1##*=}
            if [[ ! ${CYCLE_FLAG} =~ "run" ]] && [[ ! ${CYCLE_FLAG} =~ "cycle" ]];then
                echo "Invalid format: --flag=${CYCLE_FLAG}"
                exit 1
            fi
            shift
            ;;
        --disk=*)
            CYCLE_DISK=${1##*=}
            if [[ $CYCLE_DISK != "all" ]]; then
                disk_array=(${CYCLE_DISK//,/ })
                for stress_disk in "${disk_array[@]}"
                do
                    test -b /dev/${stress_disk}
                    if [[ $? -ne 0 ]]; then
                        echo "Invalid disk name: $stress_disk"
                        exit 1
                    fi
                done
            fi
            shift
            ;;
        # 启用每次重启后的密码卡性能测试。
        --enccard)
            CYCLE_ENCCARD=true
            shift
            ;;
        -m | --mem)
            shift
            CYCLE_MEM=true
            ;;
        *)
            usage
            break
            ;;
        esac
    done

    if [ -z $CYCLE_MODE ] || [ -z $CYCLE_LOOP ] || [ -z $CYCLE_FLAG ];then
        usage
    fi

    # if [ $CYCLE_MEM == true ] && [ $CYCLE_DISK != false ]; then
    #     echo "choose one: --disk or --mem"
    #     exit 1
    # fi

    # Only check once if first run power cycle test.
    check_dep
    if [[ $? -ne 0 ]];then
        echo -e "Please install dependencies..."
        exit 2
    fi

fi

# 后续启动通过标记文件恢复密码卡测试状态。
if [[ ${CYCLE_FLAG} != "run" ]] && [[ -f ${home_dir}/.enccard_enabled ]]; then
    CYCLE_ENCCARD=true
fi

# clear os env before stress test, create log directory
if [[ $CYCLE_FLAG == "run" ]]; then
    touch .main
    init_env ${home_dir}
fi

if [[ -f ${init_path}.bak ]]; then
    restore_init
fi

# check if first run or cycle
if [ ! -f ${loop_log} ];then
    loop=0
else
    loop=$(cat ${loop_log})
fi

# 记录本次启动标识和循环状态，便于核对恢复过程。
if [[ -d ${home_dir} ]]; then
    printf 'BOOT_STATE BOOT_ID=%s CYCLE_FLAG=%s ENCCARD=%s LOOP_COUNT=%s TIME=%s\n' \
        "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)" \
        "${CYCLE_FLAG}" "${CYCLE_ENCCARD}" "${loop}" "$(date '+%F %T')" >> "$cycle_log"
fi

chmod +x ${SYSTEM_INFO}
if [[ ! -d ${sysinfo_dir} ]]; then
    mkdir -p ${sysinfo_dir}
fi
./${SYSTEM_INFO} |tee -a ${sysinfo_dir}/system_info_$loop.log
if [[ $loop -ne 0 ]]; then
    compare_info=$(diff ${sysinfo_dir}/system_info_0.log ${sysinfo_dir}/system_info_$loop.log --ignore-matching-lines="^Current Speed")
fi

while [[ $loop -lt $CYCLE_LOOP ]]
do
    let loop=$loop+1
    # collectInfo $Loop
    echo $loop > ${loop_log}
    echo -e ""
    echo -e "\n`date "+%F %T"`:Test Loops $loop ${CYCLE_MODE} Start"  |tee -a $cycle_log
    echo -e ""
    if [[ -z ${compare_info} ]]; then
        white_color "HW INFO check" |tee -a $cycle_log
        green_color "[PASS]" |tee -a $cycle_log
    else
        white_color "HW INFO check" |tee -a $cycle_log
        red_color "[FAIL]" |tee -a $cycle_log
    fi
    echo -e ""
    # run stress before check system information
    chmod +x ${SYSTEM_CHECK}
    ./${SYSTEM_CHECK} -m cycle -p $loop |tee -a $cycle_log
    if [[ ${CYCLE_FLAG} == "cycle" ]] && [[ -f ${home_dir}/.enccard_enabled ]]; then
        CYCLE_ENCCARD=true
        # 按已完成的重启次数保存本圈密码卡结果。
        run_enccard_perf "$((loop - 1))" "$loop"
    fi
    echo -e ""
	if [[ ${DEBUG_MODE} == "DISK" ]]; then
	    test -f /tmp/disk_stop_flag
        if [[ $? -eq 0 ]];then
            echo -e "STOP running scripts, please check if disk count changed!" |tee -a $cycle_log
		    rm -rf .main
			rm -rf /tmp/disk_stop_flag
            exit 127
        fi
	elif [[ ${DEBUG_MODE} == "NIC" ]]; then
	    test -f /tmp/nic_stop_flag
        if [[ $? -eq 0 ]];then
            echo -e "STOP running scripts, please check if nic count changed!" |tee -a $cycle_log
		    rm -rf .main
			rm -rf /tmp/nic_stop_flag
            exit 127
        fi
	else
	    echo ""
	fi
    if [[ ${CYCLE_DISK} != false ]] && [[ ${CYCLE_MEM} != true ]]; then
        echo -e "`date "+%F %T"`:Disk Stress Loops $loop Start"  >> $disk_stress_log
        run_disk
        start_date=`date +%s`
        end_date=`expr $start_date + 300`
        while [ "$(date +%s)" -le $end_date ]
        do
            monitor_disk $end_date "$(date +%s)"
            sleep 5
        done
        echo -e ""
    fi
    if [[ ${CYCLE_MEM} == true ]] && [[ ${CYCLE_DISK} == false ]]; then
        echo -e "`date "+%F %T"`:CPU Memory Stress Loops $loop Start"  >> $mem_stress_log
        run_memory
        run_cpu
        start_date=`date +%s`
        end_date=`expr $start_date + 300`
        while [ "$(date +%s)" -le $end_date ]
        do
            monitor_usage $end_date "$(date +%s)"
            sleep 5
        done
        echo -e ""
    fi
    if [[ ${CYCLE_MEM} == true ]] && [[ ${CYCLE_DISK} != false ]]; then
        echo -e "`date "+%F %T"`:CPU Memory Disk Stress Loops $loop Start"  >> $mem_stress_log
        run_disk
        run_memory
        run_cpu
        start_date=`date +%s`
        end_date=`expr $start_date + 300`
        while [ "$(date +%s)" -le $end_date ]
        do
            monitor_usage $end_date "$(date +%s)"
            sleep 5
        done
        echo -e ""
    fi
    echo "The system will Shutdown in 10 seconds"
    sleep 1
    echo "Press Ctrl+c to stop running"
    if [[ ${CYCLE_MODE} == "DC_Cycle" ]];then
        # if [[ -f /sys/class/rtc/rtc0/wakealarm ]]; then
        #     echo "S5 delay time: "60s
        #     sleep 10
        #     echo 0 > /sys/class/rtc/rtc0/wakealarm
        #     alarm_time=`date +%s`
        #     alarm_time=`expr $alarm_time + 60`
        #     echo $alarm_time > /sys/class/rtc/rtc0/wakealarm
        #     hwclock --systohc
        #     hwclock -w
        #     backup_init
        #     auto_open
        #     auto_login
        #     init 0
        # else
        #     sleep 10
        #     backup_init
        #     auto_open
        #     auto_login
        #     ipmitool chassis power cycle
        #     sleep 10
        # fi
        sleep 10
        backup_init
        auto_open
        auto_login
        sync
        ipmitool chassis power status > /dev/null 2>&1
        if [[ $? -eq 0 ]];then
            ipmitool chassis power cycle > /dev/null 2>&1
            sleep 10
        else
            echo "S5 delay time: "60s
            sleep 10
            echo 0 > /sys/class/rtc/rtc0/wakealarm
            alarm_time=`date +%s`
            alarm_time=`expr $alarm_time + 60`
            echo $alarm_time > /sys/class/rtc/rtc0/wakealarm
            hwclock --systohc
            hwclock -w
            backup_init
            auto_open
            auto_login
            sync
            init 0
        fi
    elif [[ ${CYCLE_MODE} == "AC_Cycle" ]];then
        sleep 10
        backup_init
        auto_open
        auto_login
        sync
        ipmitool chassis power status > /dev/null 2>&1
        if [[ $? -eq 0 ]];then
            ipmitool chassis power off > /dev/null 2>&1
            sleep 10
        else
            # echo "S5 delay time: "60s
            # sleep 10
            # echo 0 > /sys/class/rtc/rtc0/wakealarm
            # alarm_time=`date +%s`
            # alarm_time=`expr $alarm_time + 60`
            # echo $alarm_time > /sys/class/rtc/rtc0/wakealarm
            # hwclock --systohc
            # hwclock -w
            backup_init
            auto_open
            auto_login
            sync
            init 0
        fi
    else
        sleep 10
        backup_init
        auto_open
        auto_login
        # 记录暖重启请求，并结束当前进程以免重启后继续计圈。
        echo "WARMBOOT_REQUEST BOOT_ID=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null) LOOP=${loop} TIME=$(date '+%F %T')" >> "$cycle_log"
        sync
        exec reboot
    fi
done
let loop=$loop+1
echo -e "\n`date "+%F %T"`:Test Loops $loop ${CYCLE_MODE} Start"  |tee -a $cycle_log
echo -e ""
if [[ -z ${compare_info} ]]; then
    white_color "HW INFO check" |tee -a $cycle_log
    green_color "[PASS]" |tee -a $cycle_log
else
    white_color "HW INFO check" |tee -a $cycle_log
    red_color "[FAIL]" |tee -a $cycle_log
fi
echo -e ""
./${SYSTEM_CHECK} -m cycle -p $loop |tee -a $cycle_log
if [[ ${CYCLE_FLAG} == "cycle" ]] && [[ -f ${home_dir}/.enccard_enabled ]]; then
    CYCLE_ENCCARD=true
    # 保存最后一次恢复启动对应的密码卡结果。
    run_enccard_perf "$((loop - 1))" "$loop"
fi

# 仅在恢复循环收尾时检查密码卡结果是否齐全。
ENCCARD_AUDIT_RC=0
if [[ ${CYCLE_FLAG} == "cycle" ]] && [[ -f ${home_dir}/.enccard_enabled ]]; then
    audit_enccard_results "$CYCLE_LOOP" || ENCCARD_AUDIT_RC=1
fi

echo -e "\n************** Test Summary **************\n" |tee -a $cycle_log
white_color "Item\t\t" |tee -a $cycle_log
white_color "Total Fail Loops" |tee -a $cycle_log
echo -e "\n-------------------------------------------" |tee -a $cycle_log
for item_name in "dmesg info" "messages" "sdr elist" "sel elist" "disk info" "smart info" "raid info" "eth info" "nic info" "pcie device"
do 
    white_color "[${item_name}]" |tee -a $cycle_log
    red_color $(cat $cycle_log |grep FAIL |grep "${item_name}"|wc -l) |tee -a $cycle_log
done

# compress each result directory to decrease space
cd ${home_dir}
for single_log in "1.System_info" "2.System_log" "3.SDR_elist_log" "4.SEL_elist_log" "5.Disk_info_log" "6.RAID_info_log"  "7.ETH_info_log" "8.NIC_info_log"  "9.PCIE_info_log" "error_log"
do
    test -d ${single_log}
    if [[ $? -eq 0 ]];then
        zip -r ${single_log}.zip ${single_log}/ > /dev/null 2>&1
        if [[ $? -eq 0 ]];then
            sync
            sleep 1
            rm -rf ${single_log}
            sync
            sleep 1
        fi
    fi
done
cd $CUR_DIR

# compress stress test result at working directory
if [[ -d ${home_dir} ]]; then
    tar -zcf ${product_serial}-cycle-logs-$(date +%s).tar.gz -C /home/root/${product_serial} cycle_test
fi
rm -rf .main
# 完整性检查缺项时以非零状态结束，避免静默报完成。
if [[ ${ENCCARD_AUDIT_RC} -ne 0 ]]; then
    exit 1
fi
