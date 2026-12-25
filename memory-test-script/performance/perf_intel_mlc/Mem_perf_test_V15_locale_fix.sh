#!/bin/bash
#****************************************************************#
# ScriptName: mem_perf_test.sh
# Author: $SHTERM_REAL_USER@alibaba-inc.com
# Create Date: 2019-01-02 21:06
# Modify Author: $SHTERM_REAL_USER@alibaba-inc.com
# Modify Date: 2023-03-06 16:36
# Function: used for multi core stream test and MLC test
#***************************************************************#

#******************change list********************
#******************2020/04/23 choose max value of 20cycle stream test ——wangdie**********
#******************2020/07/22 use mlc_V3.9 ——wangdie*************************************
#******V7**********2020/08/07 increase Numa_change funtion  ——chenlijian*****************
#******V9**********2020/12/31 Optimize the way of binding core for stream --clj**********
#******V14**********2022/12/23 优化自动绑核计算***
#******V15**********200230304 优化绑核方式，按Stream物理核平均取的方式
#使用了 qwen-coder 修复了脚本问题，包括：因中文环境导致的命令解析报错，日志目录无法创建或找不到的问题。

#!/bin/bash
# 修复1: 强制英文环境
export LANG=C

MLC=./mlc                                       # default, this script should be located with the mlc test program
BUF_SZ=400000                                   # used in MLC perthread files
SAMPLE_TIME=120                                  # MLC test time for each items
DELAYS=(0 50 100 200 300 400 500 700 850 1000 1150 1300 1500 1700 2500 3500 5000 20000 40000 80000)
# 获取当前绝对路径
PWD=`pwd`

#****************************************

###server base info
# 修复2: 增加去除冒号(:)的逻辑，防止文件名非法
Module_PN=`dmidecode -t memory |grep -i "part number"|head -n 1|awk -F: '{print $2}' | tr -d ' ' | tr -d '():'`
if [ -z "$Module_PN" ]; then Module_PN="UnknownMEM"; fi

Module_number=`dmidecode -t memory |grep -i "rank"|grep -v -i "UnKnown" |wc -l`

# 修复3: 清洗 CPU 型号中的空格、括号和冒号
CPU_Model=`lscpu | grep -i "model name" | head -n 1 | sed 's/.*Model name:[ \t]*//' | tr -s ' ' '_' | tr -d '():'`
if [ -z "$CPU_Model" ]; then CPU_Model="UnknownCPU"; fi

TestTime=`date "+%Y-%m-%d"`

# 修复4: 使用绝对路径 (${PWD}/...)
Test_log_path="${PWD}/${CPU_Model}_${Module_PN}_${Module_number}DIMM_mem_perf"

CPU_per_server=`lscpu | grep "Socket(s):" |awk '{print $2}'`
 #server CPU thread and cores 
process_count=`cat /proc/cpuinfo | grep process | wc -l`
core_count=`lscpu | grep "Core(s) per socket:" |awk '{print $4}'`  #Core(s) per socket
BW_CPUS=$(($core_count-1))

# 创建目录 (使用绝对路径)
if [ ! -d "$Test_log_path" ]; then
mkdir -p "$Test_log_path"
fi

DRAM_PERTHREAD=${Test_log_path}/dram_perthread.txt

#get basic server info
function server_info() {
    Numa_nodes=`lscpu |grep -i "NUMA node(s):" |awk '{print $3}'`
    if [ -z "$Numa_nodes" ]; then Numa_nodes=1; fi

    if [ "$Numa_nodes" -le "1" ];
    then
    Numa_type=Numa_off
    else
    Numa_type=Numa_on
    fi
    timestamp=$Numa_type

    # 创建子目录
    if [ ! -d "${Test_log_path}/${timestamp}" ]; then
    mkdir -p "${Test_log_path}/${timestamp}"
    fi

    testlog="${Test_log_path}/${timestamp}/${CPU_Model}_${Module_PN}_${Module_number}DIMM_mem_perf_${Numa_type}_$TestTime.log"  ###
    Baseinfo="${Test_log_path}/${timestamp}/${CPU_Model}_${Module_PN}_${Module_number}DIMM_mem_perf_${Numa_type}_Baseinfo.log"  ###

    echo "*****************CPU Info************" >>$testlog
    lscpu >>$testlog
    echo -e "\n" >>$testlog
    echo "*****************memory DIMM info**********" >>$testlog
    os_version=`uname -a|awk '{print $3}'|awk '{split($0,b,".");print b[1]}'`
    if  [ "${os_version}" == "4" ] || [ "${os_version}" == "5" ];then
    dmidecode -t memory |grep -e "Locator: CPU" -e "Manufacturer" -e "Part Number" |awk '{if (NR%3==0){print $0} else {printf"%s ",$0}}'>>$testlog
    elif [ "${os_version}" == "3" ];then
    dmidecode -t memory |grep -e "Locator: CPU" -e "Manufacturer" -e "Part Number" |awk '{if (NR%4==0){print $0} else {printf"%s ",$0}}'>>$testlog
    else
    echo "can not detect os version">>$testlog
    fi
    # lscpu |grep -i "model name" >>$testlog
    echo -e "\n" >>$testlog
    echo "*******************Numa check***************">>$Baseinfo
    dmesg |grep -i "numa" >>$Baseinfo
    echo -e "\n" >>$Baseinfo
    CPU_per_server=`lscpu | grep "Socket(s):" |awk '{print $2}'`
    #server CPU thread and cores 
    echo "*****************CPU Info************" >>$Baseinfo
    lscpu >>$Baseinfo
    echo -e "\n" >>$Baseinfo
    echo "*****************memory DIMM info**********" >>$Baseinfo
    dmidecode -t memory >>$Baseinfo
    echo "*****************BIOS info**********" >>$Baseinfo
    dmidecode -t bios >>$Baseinfo
    echo "*****************FRU info**********" >>$Baseinfo
    ipmitool fru >>$Baseinfo
    echo "*****************Stream info**********" >>$Baseinfo
}

# 辅助函数：安全提取数值，提取不到返回0
function safe_extract_val() {
    # 参数1: 关键字, 参数2: 文件路径
    # grep -w 匹配单词，head -n 1 确保只取一行，awk 取第二列
    val=$(grep -w "$1" "$2" | head -n 1 | awk '{print $2}')
    
    # 正则判断：是否为数字（支持整数和浮点数）
    if [[ "$val" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
        echo "$val"
    else
        echo "0"
    fi
}

# 辅助函数：安全比较两个浮点数，返回 1 (True) 或 0 (False)
function safe_compare() {
    # 参数1: 新值, 参数2: 旧最大值
    awk -v n="$1" -v m="$2" 'BEGIN {print (n>m)?1:0}'
}

#DRAM bandwidth stream test
function stream_test(){
    ls |grep -i stream_arm
    if [ $? -eq 0 ];then
    sleep 1
    else
    #stream tool compilation method
    # 修复: 静默解压覆盖
    unzip -o -q ${PWD}/STREAM-master.zip
    cd ${PWD}/STREAM-master/

    max_stream_array_size='400000000'
    L3_cache=`lscpu |grep "L3 cache"|awk '{print $3}' |cut -d'K' -f 1`
    if [ -z "$L3_cache" ]; then L3_cache=10240; fi

    stream_array_size=$((${L3_cache} * 10000))

    if [ $stream_array_size -gt $max_stream_array_size ];then
        stream_array_size=$max_stream_array_size
    fi

    gcc -O3 stream.c -fopenmp -DSTREAM_ARRAY_SIZE=${stream_array_size} -DNTIMES=30 -mcmodel=large -o stream.o

    echo "gcc -O3 stream.c -fopenmp -DSTREAM_ARRAY_SIZE=${stream_array_size} -DNTIMES=30 -mcmodel=large -o stream.o" >>$Baseinfo
    mv stream.o ../stream_Intel
    cd ..
    fi	
        
    # run gcc compiled stream
    Full_Core=$((${core_count} * 2 * ${CPU_per_server}))
    Total_Cores=$((${core_count} * ${CPU_per_server}))
    if [ "${CPU_per_server}" == "4" ];then
    omp_thread="8 "
    elif [ "${CPU_per_server}" == "2" ];then
    omp_thread="2 4 8 16"
    else
    omp_thread="2 4 8 16"
    fi
    for ((Cores=32;Cores<$Full_Core;Cores=$Cores + 32))
    do
        omp_thread="$omp_thread $Cores"
    done
    omp_thread="$omp_thread $Full_Core"
    echo -e "\n" >>$testlog
    echo $omp_thread >>$testlog

    echo "OMP_NUM_THREADS is ${omp_thread}"
    echo "Total_Cores is ${Total_Cores}"

    for OMP_NUM_THREADS in $omp_thread;do
    if [ "${CPU_per_server}" == "2" ];then
    echo ${OMP_NUM_THREADS}
        if [ "${OMP_NUM_THREADS}" -le "${Total_Cores}" ];then
        gap=$(((${OMP_NUM_THREADS} / 2) - 1))
        setcmd="taskset -c 0-$gap,$core_count-$(($core_count +$gap))"
        else
        OMP_NUM_THREADS_1=$((${OMP_NUM_THREADS} - ${Total_Cores}))
        gap=$(((${OMP_NUM_THREADS_1} / 2) - 1))
        setcmd="taskset -c 0-$(($Total_Cores - 1)),$(((2 * $core_count)))-$((((2 * $core_count) +$gap))),$(((3 * $core_count)))-$((((3 * $core_count) +$gap)))"
        fi
    elif [ "${CPU_per_server}" == "4" ];then
        gap=$((($OMP_NUM_THREADS / 8) -1))
        setcmd="taskset -c 0-$gap,$core_count-$(($core_count +$gap)),$(((2 * $core_count)))-$((((2 * $core_count) +$gap))),$(((3 * $core_count)))-$((((3 * $core_count) +$gap))),$(((4 * $core_count)))-$((((4 * $core_count) +$gap))),$(((5 * $core_count)))-$((((5 * $core_count) +$gap))),$(((6 * $core_count)))-$((((6 * $core_count) +$gap))),$(((7 * $core_count)))-$((((7 * $core_count) +$gap)))"
    elif [ "${CPU_per_server}" == "1" ];then
        
        setcmd="taskset -c 0-$(($OMP_NUM_THREADS - 1))" 

    fi
    echo $setcmd >>$Baseinfo
    echo "**************Stream test result of $OMP_NUM_THREADS THREADS ********">>$testlog
        current_Copy_max=0
        current_Scale_max=0
        current_Add_max=0
        current_Triad_max=0
        
        for((i=0;i<20;i++))
        do
    #free 内存3/4,释放 linux cache占用内存
    #	free pagecache:
            echo 1 > /proc/sys/vm/drop_caches
    #    free dentries and inodes:
            echo 2 > /proc/sys/vm/drop_caches
    #    free pagecache, dentries and inodes:
            echo 3 > /proc/sys/vm/drop_caches
            sleep 3
            echo " $OMP_NUM_THREADS $setcmd">>${Test_log_path}/OMP_NUM_THREADS_temp.txt
            
            # 执行 stream 测试
            $setcmd ./stream_Intel >>${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt 2>&1
            
            # 使用辅助函数安全提取数值，防止变量为空或包含非法字符
            temp_file="${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt"
            temp_Copy_new=$(safe_extract_val "Copy" "$temp_file")
            temp_Scale_new=$(safe_extract_val "Scale" "$temp_file")
            temp_Add_new=$(safe_extract_val "Add" "$temp_file")
            temp_Triad_new=$(safe_extract_val "Triad" "$temp_file")

            # 使用 awk 比较，彻底解决 [: too many arguments 问题
            if [ $(safe_compare "$temp_Copy_new" "$current_Copy_max") -eq 1 ]
            then
                current_Copy_max=$temp_Copy_new
                cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt >${Test_log_path}/${OMP_NUM_THREADS}_temp_Copy.txt
            fi	
            if [ $(safe_compare "$temp_Scale_new" "$current_Scale_max") -eq 1 ]
            then
                current_Scale_max=$temp_Scale_new
                cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt >${Test_log_path}/${OMP_NUM_THREADS}_temp_Scale.txt
            fi	
            if [ $(safe_compare "$temp_Add_new" "$current_Add_max") -eq 1 ]
            then
                current_Add_max=$temp_Add_new
                cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt >${Test_log_path}/${OMP_NUM_THREADS}_temp_Add.txt
            fi	
            if [ $(safe_compare "$temp_Triad_new" "$current_Triad_max") -eq 1 ]
            then
                current_Triad_max=$temp_Triad_new
                cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt >${Test_log_path}/${OMP_NUM_THREADS}_temp_Triad.txt
            fi	
            echo "time:${i},Copy:$temp_Copy_new,current_Copy_max:$current_Copy_max" >>$testlog
            echo "time:${i},Scale:$temp_Scale_new,current_Scale_max:$current_Scale_max" >>$testlog
            echo "time:${i},Add:$temp_Add_new,current_Add_max:$current_Add_max" >>$testlog
            echo "time:${i},Triad:$temp_Triad_new,current_Triad_max:$current_Triad_max" >>$testlog
            
        done
        # 防止文件不存在导致报错
        if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Copy.txt" ]; then
            cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_Copy.txt |sed '28,$d' >>$testlog
        fi
        if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Scale.txt" ]; then
            cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_Scale.txt |grep Scale >>$testlog
        fi
        if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Add.txt" ]; then
            cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_Add.txt |grep Add >>$testlog
        fi
        if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Triad.txt" ]; then
            cat ${Test_log_path}/${OMP_NUM_THREADS}_temp_Triad.txt |grep -A 3 Triad >>$testlog
        fi

        rm -f  ${Test_log_path}/${OMP_NUM_THREADS}_temp_*.txt
    sleep 5
        done
}


#DRAM bandwidth MLC test
function MLC_test() {
	
#latency	test
$MLC --latency_matrix  > ${Test_log_path}/${timestamp}/idle_seq_latency.txt  #Local idle latency
    cat ${Test_log_path}/${timestamp}/idle_seq_latency.txt | grep -A 7 "Command line parameters"
    cat ${Test_log_path}/${timestamp}/idle_seq_latency.txt | grep -A 7 "Command line parameters" >>$testlog
   echo -n "DRAM idle random     latency: "
   echo -n "DRAM idle random     latency: ">>$testlog
   $MLC --latency_matrix -l256  > ${Test_log_path}/${timestamp}/idle_rnd_latency.txt
   cat ${Test_log_path}/${timestamp}/idle_rnd_latency.txt | grep -A 7 "Command line parameters"
   cat ${Test_log_path}/${timestamp}/idle_rnd_latency.txt | grep -A 7 "Command line parameters">>$testlog

#bandwidth test
 BW_ARRAY=(
   #  CPUs            Traffic type   seq or rand  buffer size   dram or dram   dram path     output filename   for 2 CPU condition
      "0-$BW_CPUS     R              seq          $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     R              seq          $BUF_SZ       dram               bw_seq_READ_$BW_CPUS.txt"
      "0-$BW_CPUS     R              rand         $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     R              rand         $BUF_SZ       dram               bw_rnd_READ_$BW_CPUS.txt"
      "0-$BW_CPUS     W6             seq          $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W6             seq          $BUF_SZ       dram               bw_seq_WRNT_$BW_CPUS.txt"
      "0-$BW_CPUS     W6             rand         $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W6             rand         $BUF_SZ       dram               bw_rnd_WRNT_$BW_CPUS.txt"
      "0-$BW_CPUS     W7             seq          $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W7             seq          $BUF_SZ       dram               bw_seq_W7_$BW_CPUS.txt"
      "0-$BW_CPUS     W7             rand         $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W7             rand         $BUF_SZ       dram               bw_rnd_W7_$BW_CPUS.txt"
      "0-$BW_CPUS     W5             seq          $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W5             seq          $BUF_SZ       dram               bw_seq_W5_$BW_CPUS.txt"
      "0-$BW_CPUS     W5             rand         $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W5             rand         $BUF_SZ       dram               bw_rnd_W5_$BW_CPUS.txt"
      "0-$BW_CPUS     W2             seq          $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W2             seq          $BUF_SZ       dram               bw_seq_W2_$BW_CPUS.txt"
      "0-$BW_CPUS     W2             rand         $BUF_SZ       dram                \n $core_count-$(($BW_CPUS +$core_count ))     W2             rand         $BUF_SZ       dram               bw_rnd_W2_$BW_CPUS.txt"
      "$core_count-$(($BW_CPUS +$core_count ))     R              seq          $BUF_SZ       dram                \n 0-$BW_CPUS     R              seq          $BUF_SZ       dram               bw_seq_READ_remote.txt"
      "$core_count-$(($BW_CPUS +$core_count ))     R              rand         $BUF_SZ       dram                \n 0-$BW_CPUS     R              rand         $BUF_SZ       dram               bw_rnd_READ_remote.txt"
      "$core_count-$(($BW_CPUS +$core_count ))     W6             seq          $BUF_SZ       dram                \n 0-$BW_CPUS     W6             seq          $BUF_SZ       dram               bw_seq_WRNT_remote.txt"
      "$core_count-$(($BW_CPUS +$core_count ))     W6             rand         $BUF_SZ       dram                \n 0-$BW_CPUS     W6             rand         $BUF_SZ       dram               bw_rnd_WRNT_remote.txt"
   )
      
   for LN in "${BW_ARRAY[@]}"
   do
      TOK=( $LN )
      echo -e ${TOK[0]} ${TOK[1]} ${TOK[2]} ${TOK[3]} ${TOK[4]} ${TOK[5]}  ${TOK[6]} ${TOK[7]}  ${TOK[8]}  ${TOK[9]}  ${TOK[10]}   > $DRAM_PERTHREAD
      echo -n "max DRAM  bandwidth for ${TOK[1]} ${TOK[11]} - Delay, nS, MBPS: "
      echo -n "max DRAM  bandwidth for ${TOK[1]} ${TOK[11]} - Delay, nS, MBPS: " >>$testlog
      $MLC --loaded_latency -d0 -o$DRAM_PERTHREAD -t$SAMPLE_TIME -T > ${Test_log_path}/${timestamp}/${TOK[11]}
      cat ${Test_log_path}/${timestamp}/${TOK[11]} | sed -n -e '/==========================/,$p' | tail -n+2
      cat ${Test_log_path}/${timestamp}/${TOK[11]} | sed -n -e '/==========================/,$p' | tail -n+2>>$testlog
   done 	

$MLC >>$testlog	
sleep 3	
./stream_Intel>>$testlog	
##latency test
#!/bin/bash
nodes=`lscpu | grep "NUMA node(s):" | awk '{print $3}'`

for ((node=0;node<$nodes;node++))
do
       numactl -N 0 -m $node ./lat_mem_rd -P 1 -N 3 2048M 1024 >>$testlog 2>&1
done

}
function Numa_change(){
Test_case="Mem_perf_test_V15"
PWD=`pwd`
if [ "`cat $Test_log_path/Numa_change.txt|wc -l `" = 0 ];then
# echo "Numa_change file not exist! making file ..."
echo "0" > $Test_log_path/Numa_change.txt
chmod +x /etc/rc.d/rc.local
echo "sleep 30;cd ${PWD}; nohup sh -x ${PWD}/${Test_case}.sh $1  & " >>/etc/rc.d/rc.local
fi
if [ "`cat $Test_log_path/Numa_change.txt`" -eq "0" ];then 
	count=`cat $Test_log_path/Numa_change.txt`		
	count=$((count+1))
	echo "$count" > $Test_log_path/Numa_change.txt
	echo "Reboot to make numa change take effect !"
    sleep 10
	Numa_node=`lscpu |grep -i "NUMA node(s):" |awk '{print $3}'`
if [ "$Numa_node" -le "1" ];
then
ipmitool raw 0x3e 0x5c 0x5 0x01 0x81                #turn Numa off to Numa on
ipmitool  raw 0x3e 0x5c 0x0 0x01 0x81
else
ipmitool raw 0x3e 0x5c 0x5 0x01 0x80                #turn Numa on to Numa off
ipmitool  raw 0x3e 0x5c 0x0 0x01 0x81 
fi
	
	reboot
	fi
    if [ "`cat $Test_log_path/Numa_change.txt`" -eq "1" ];then
	sed -i '/'Mem_perf_*'/'d /etc/rc.d/rc.local
	echo "Mem_perf_test_mission_completed" >>${Test_log_path}/Mem_perf_test_mission_completed.txt
	return 0
	fi
}

###########****main*****
server_info
stream_test
MLC_test
Numa_change