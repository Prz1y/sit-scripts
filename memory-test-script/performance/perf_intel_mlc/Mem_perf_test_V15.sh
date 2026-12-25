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
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
WORK_DIR="$SCRIPT_DIR"
MLC="${SCRIPT_DIR}/mlc"                          # default, this script should be located with the mlc test program
BUF_SZ=400000                                   # used in MLC perthread files
SAMPLE_TIME=120                                  # MLC test time for each items
DELAYS=(0 50 100 200 300 400 500 700 850 1000 1150 1300 1500 1700 2500 3500 5000 20000 40000 80000)
#****************************************

trim_value() {
echo "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

get_lscpu_value() {
lscpu | awk -F: -v keys="$1" '
BEGIN {
    split(keys, arr, /\|/)
}
{
    gsub(/：/, ":", $0)
    label = $1
    gsub(/^[ \t]+|[ \t]+$/, "", label)
    for (i in arr) {
        if (label == arr[i]) {
            value = $2
            gsub(/^[ \t]+|[ \t]+$/, "", value)
            print value
            exit
        }
    }
}'
}

sanitize_path_component() {
echo "$1" | tr ' /' '__' | tr -cd '[:alnum:]_.-'
}

###server base info
Module_PN_RAW=`dmidecode -t memory | awk -F: '/Part Number:/ {value=$2; gsub(/^[ \t]+|[ \t]+$/, "", value); if (value != "" && value !~ /NO DIMM/i) {print value; exit}}'`
Module_PN=`sanitize_path_component "$Module_PN_RAW"`
if [ -z "$Module_PN" ]; then
Module_PN="unknown_dimm"
fi

Module_number=`dmidecode -t memory |grep -i "rank"|grep -v -i "UnKnown" |wc -l`
Module_number=`trim_value "$Module_number"`
if ! echo "$Module_number" | grep -Eq '^[0-9]+$'; then
Module_number=0
fi

CPU_Model_RAW=`get_lscpu_value 'Model name|型号名称|BIOS Model name'`
CPU_Model=`sanitize_path_component "$CPU_Model_RAW"`
if [ -z "$CPU_Model" ]; then
CPU_Model="unknown_cpu"
fi

TestTime=`date "+%Y-%m-%d"`
Test_log_path=${SCRIPT_DIR}/${CPU_Model}_${Module_PN}_${Module_number}DIMM_mem_perf
CPU_per_server=`get_lscpu_value 'Socket(s)|座'`
CPU_per_server=`trim_value "$CPU_per_server"`
if ! echo "$CPU_per_server" | grep -Eq '^[0-9]+$'; then
CPU_per_server=1
fi

core_count=`get_lscpu_value 'Core(s) per socket|每个座的核数'`  #Core(s) per socket
core_count=`trim_value "$core_count"`
if ! echo "$core_count" | grep -Eq '^[0-9]+$'; then
core_count=1
fi

threads_per_core=`get_lscpu_value 'Thread(s) per core|每个核的线程数'`
threads_per_core=`trim_value "$threads_per_core"`
if ! echo "$threads_per_core" | grep -Eq '^[0-9]+$'; then
threads_per_core=1
fi

logical_cpu_count=`get_lscpu_value 'CPU(s)|CPU'`
logical_cpu_count=`trim_value "$logical_cpu_count"`
if ! echo "$logical_cpu_count" | grep -Eq '^[0-9]+$'; then
logical_cpu_count=$((${core_count} * ${threads_per_core} * ${CPU_per_server}))
fi

BW_CPUS=$(($core_count-1))
if [ ! -d "$Test_log_path" ]; then
mkdir -p "$Test_log_path"
fi
DRAM_PERTHREAD=${Test_log_path}/dram_perthread.txt
STREAM_BIN="${SCRIPT_DIR}/stream_Intel"

append_omp_thread() {
    new_thread="$1"
    current_threads="$2"

    if [ -z "$new_thread" ] || [ "$new_thread" -le 0 ]; then
        echo "$current_threads"
        return
    fi

    if [ "$new_thread" -gt "$Full_Core" ]; then
        new_thread="$Full_Core"
    fi

    if [ -z "$current_threads" ]; then
        echo "$new_thread"
        return
    fi

    for existing_thread in $current_threads; do
        if [ "$existing_thread" -eq "$new_thread" ]; then
            echo "$current_threads"
            return
        fi
    done

    echo "$current_threads $new_thread"
}
#get basic server info
function server_info() {
Numa_nodes=`get_lscpu_value 'NUMA node(s)|NUMA 节点'`
if ! echo "$Numa_nodes" | grep -Eq '^[0-9]+$'; then
Numa_nodes=1
fi
if [ "$Numa_nodes" -le "1" ];
then
Numa_type=Numa_off
else
Numa_type=Numa_on
fi
timestamp=$Numa_type
if [ ! -d "${Test_log_path}/${timestamp}" ]; then
mkdir -p "${Test_log_path}/${timestamp}"
fi

testlog="${Test_log_path}/${timestamp}/${CPU_Model}_${Module_PN}_${Module_number}DIMM_mem_perf_${Numa_type}_$TestTime.log"  ###
Baseinfo="${Test_log_path}/${timestamp}/${CPU_Model}_${Module_PN}_${Module_number}DIMM_mem_perf_${Numa_type}_Baseinfo.log"  ###

echo "*****************CPU Info************" >>"$testlog"
lscpu >>"$testlog"
echo -e "\n" >>"$testlog"
echo "*****************memory DIMM info**********" >>"$testlog"
os_version=`uname -a|awk '{print $3}'|awk '{split($0,b,".");print b[1]}'`
 if  [ "${os_version}" == "4" ] || [ "${os_version}" == "5" ];then
 dmidecode -t memory |grep -e "Locator: CPU" -e "Manufacturer" -e "Part Number" |awk '{if (NR%3==0){print $0} else {printf"%s ",$0}}'>>"$testlog"
 elif [ "${os_version}" == "3" ];then
 dmidecode -t memory |grep -e "Locator: CPU" -e "Manufacturer" -e "Part Number" |awk '{if (NR%4==0){print $0} else {printf"%s ",$0}}'>>"$testlog"
 else
 echo "can not detect os version">>"$testlog"
 fi
# lscpu |grep -i "model name" >>$testlog
echo -e "\n" >>"$testlog"
echo "*******************Numa check***************">>"$Baseinfo"
dmesg |grep -i "numa" >>"$Baseinfo"
echo -e "\n" >>"$Baseinfo"
CPU_per_server=`get_lscpu_value 'Socket(s)|座'`
CPU_per_server=`trim_value "$CPU_per_server"`
if ! echo "$CPU_per_server" | grep -Eq '^[0-9]+$'; then
CPU_per_server=1
fi
 #server CPU thread and cores 
echo "*****************CPU Info************" >>"$Baseinfo"
lscpu >>"$Baseinfo"
echo -e "\n" >>"$Baseinfo"
echo "*****************memory DIMM info**********" >>"$Baseinfo"
dmidecode -t memory >>"$Baseinfo"
echo "*****************BIOS info**********" >>"$Baseinfo"
dmidecode -t bios >>"$Baseinfo"
echo "*****************FRU info**********" >>"$Baseinfo"
ipmitool fru >>"$Baseinfo"
echo "*****************Stream info**********" >>"$Baseinfo"
}

#DRAM bandwidth stream test

function stream_test(){
if [ -x "$STREAM_BIN" ];then
sleep 1
else
#stream tool compilation method
if [ -d "${WORK_DIR}/STREAM-master" ];then
cd "${WORK_DIR}/STREAM-master/" || return 1
elif [ -f "${WORK_DIR}/STREAM-master.zip" ];then
cd "${WORK_DIR}" || return 1
unzip "${WORK_DIR}/STREAM-master.zip"
cd "${WORK_DIR}/STREAM-master/" || return 1
else
echo "STREAM-master directory not found and STREAM-master.zip is missing" >>"$Baseinfo"
return 1
fi

max_stream_array_size='400000000'
#stream_array_size=$(echo "scale=2;`free -m | grep Mem | awk '{print $4}'` * 1024 * 1024 / 32" | bc | cut -d'.' -f 1) ##for arm
L3_cache=`lscpu | awk '
{
    gsub(/：/, ":", $0)
}
/^(L3 cache|L3 缓存)[[:space:]]*:/ {
    split($0, arr, ":")
    value = arr[2]
    gsub(/^[ \t]+|[ \t]+$/, "", value)
    split(value, parts, " ")
    size = parts[1]
    unit = parts[2]
    if (unit ~ /^MiB$/ || unit ~ /^MB$/) {
        printf "%d", size * 1024
    } else if (unit ~ /^KiB$/ || unit ~ /^KB$/ || unit == "") {
        printf "%d", size
    } else if (unit ~ /^GiB$/ || unit ~ /^GB$/) {
        printf "%d", size * 1024 * 1024
    }
    exit
}'`
if ! echo "$L3_cache" | grep -Eq '^[0-9]+$'; then
L3_cache=0
fi
stream_array_size=$((${L3_cache} * 10000))

if [ $stream_array_size -gt $max_stream_array_size ];then
    stream_array_size=$max_stream_array_size
fi

gcc -O3 stream.c -fopenmp -DSTREAM_ARRAY_SIZE=${stream_array_size} -DNTIMES=30 -mcmodel=large -o stream.o

echo "gcc -O3 stream.c -fopenmp -DSTREAM_ARRAY_SIZE=${stream_array_size} -DNTIMES=30 -mcmodel=large -o stream.o" >>"$Baseinfo"
mv stream.o "$STREAM_BIN"
cd "${WORK_DIR}" || return 1
fi	
	
# run gcc compiled stream
Full_Core=${logical_cpu_count}
Total_Cores=$((${core_count} * ${CPU_per_server}))

if [ "$Full_Core" -lt "$Total_Cores" ]; then
    Full_Core=$Total_Cores
fi

omp_thread=""
for base_thread in 2 4 8 16 32; do
    omp_thread=`append_omp_thread "$base_thread" "$omp_thread"`
done

if [ "$Total_Cores" -gt 32 ]; then
    omp_thread=`append_omp_thread "$Total_Cores" "$omp_thread"`
fi

if [ "$Full_Core" -gt "$Total_Cores" ]; then
    omp_thread=`append_omp_thread "$Full_Core" "$omp_thread"`
fi

for ((Cores=64;Cores<$Full_Core;Cores=$Cores + 32))
do
    omp_thread=`append_omp_thread "$Cores" "$omp_thread"`
done

omp_thread=`append_omp_thread "$Full_Core" "$omp_thread"`
echo -e "\n" >>"$testlog"
echo $omp_thread >>"$testlog"

echo "OMP_NUM_THREADS is ${omp_thread}"
echo "Total_Cores is ${Total_Cores}"
echo "Full_Core is ${Full_Core}"
echo "threads_per_core is ${threads_per_core}"

for OMP_NUM_THREADS in $omp_thread;do
  if [ "${CPU_per_server}" == "2" ];then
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
  echo $setcmd >>"$Baseinfo"
echo "**************Stream test result of $OMP_NUM_THREADS THREADS ********">>"$testlog"
	current_Copy_max=0
	current_Scale_max=0
	current_Add_max=0
	current_Triad_max=0
	
	for((i=0;i<20;i++))
	do
		# Clear page cache before each stream run to reduce cache residue impact.
		sync
		echo 3 > /proc/sys/vm/drop_caches
		sleep 3
		echo " $OMP_NUM_THREADS $setcmd">>"${Test_log_path}/OMP_NUM_THREADS_temp.txt"
		$setcmd "$STREAM_BIN" >>"${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt"
		

		sleep 1
		temp_Copy_new=`cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt"|grep -w Copy|awk '{print $2}'`
		temp_Scale_new=`cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt"|grep -w Scale|awk '{print $2}'`
		temp_Add_new=`cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt"|grep -w Add|awk '{print $2}'`
		temp_Triad_new=`cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt"|grep -w Triad|awk '{print $2}'`
		if [ `echo "$temp_Copy_new > $current_Copy_max"|bc` -eq 1 ]
		then
			current_Copy_max=$temp_Copy_new
			cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt" >"${Test_log_path}/${OMP_NUM_THREADS}_temp_Copy.txt"
		fi	
		if [ `echo "$temp_Scale_new > $current_Scale_max"|bc` -eq 1 ]
		then
			current_Scale_max=$temp_Scale_new
			cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt" >"${Test_log_path}/${OMP_NUM_THREADS}_temp_Scale.txt"
		fi	
		if [ `echo "$temp_Add_new > $current_Add_max"|bc` -eq 1 ]
		then
			current_Add_max=$temp_Add_new
			cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt" >"${Test_log_path}/${OMP_NUM_THREADS}_temp_Add.txt"
		fi	
		if [ `echo "$temp_Triad_new > $current_Triad_max"|bc` -eq 1 ]
		then
			current_Triad_max=$temp_Triad_new
			cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_${i}.txt" >"${Test_log_path}/${OMP_NUM_THREADS}_temp_Triad.txt"
		fi	
		echo "time:${i},Copy:$temp_Copy_new,current_Copy_max:$current_Copy_max" >>"$testlog"
		echo "time:${i},Scale:$temp_Scale_new,current_Scale_max:$current_Scale_max" >>"$testlog"
		echo "time:${i},Add:$temp_Add_new,current_Add_max:$current_Add_max" >>"$testlog"
		echo "time:${i},Triad:$temp_Triad_new,current_Triad_max:$current_Triad_max" >>"$testlog"
		
	done
	if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Copy.txt" ]; then
		cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_Copy.txt" |sed '28,$d' >>"$testlog"
	else
		echo "WARN: ${OMP_NUM_THREADS}_temp_Copy.txt not found" >>"$testlog"
	fi
	if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Scale.txt" ]; then
		cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_Scale.txt" |grep Scale >>"$testlog"
	else
		echo "WARN: ${OMP_NUM_THREADS}_temp_Scale.txt not found" >>"$testlog"
	fi
	if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Add.txt" ]; then
		cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_Add.txt" |grep Add >>"$testlog"
	else
		echo "WARN: ${OMP_NUM_THREADS}_temp_Add.txt not found" >>"$testlog"
	fi
	if [ -f "${Test_log_path}/${OMP_NUM_THREADS}_temp_Triad.txt" ]; then
		cat "${Test_log_path}/${OMP_NUM_THREADS}_temp_Triad.txt" |grep -A 3 Triad >>"$testlog"
	else
		echo "WARN: ${OMP_NUM_THREADS}_temp_Triad.txt not found" >>"$testlog"
	fi
	rm -f  "${Test_log_path}/${OMP_NUM_THREADS}"_temp_*.txt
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
"$STREAM_BIN">>$testlog	
##latency test
#!/bin/bash
nodes=`get_lscpu_value 'NUMA node(s)|NUMA 节点'`
nodes=`trim_value "$nodes"`
if ! echo "$nodes" | grep -Eq '^[0-9]+$'; then
nodes=1
fi

for ((node=0;node<$nodes;node++))
do
       numactl -N 0 -m $node ./lat_mem_rd -P 1 -N 3 2048M 1024 >>$testlog 2>&1
done

}
function Numa_change(){
Test_case="Mem_perf_test_V15"
if [ "`cat $Test_log_path/Numa_change.txt|wc -l `" = 0 ];then
echo "Numa_change file not exist! making file ..."
echo "0" > $Test_log_path/Numa_change.txt
chmod +x /etc/rc.d/rc.local
echo "sleep 30;cd ${WORK_DIR}; nohup sh -x ${WORK_DIR}/${Test_case}.sh $1  & " >>/etc/rc.d/rc.local
fi
if [ "`cat $Test_log_path/Numa_change.txt`" -eq "0" ];then 
	count=`cat $Test_log_path/Numa_change.txt`		
	count=$((count+1))
	echo "$count" > $Test_log_path/Numa_change.txt
	echo "Reboot to make numa change take effect !"
    sleep 10
	Numa_node=`get_lscpu_value 'NUMA node(s)|NUMA 节点'`
	Numa_node=`trim_value "$Numa_node"`
	if ! echo "$Numa_node" | grep -Eq '^[0-9]+$'; then
	Numa_node=1
	fi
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
