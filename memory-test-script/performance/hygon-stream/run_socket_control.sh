#!/bin/bash

# 设置语言
export LANG=en_US.UTF-8
source /etc/os-release

# 定义常量（不可修改）
HYGON_VENDOR_ID="HygonGenuine"
INTEL_VENDOR_ID="GenuineIntel"
COMPILER_TYPE_OPENCC="opencc"
COMPILER_TYPE_GCC="gcc"
RUN_TYPE_MULTI="multi"
RUN_TYPE_SINGLE="single"
HUGEPAGE_STATUS_NEVER="never"
HUGEPAGE_STATUS_ALWAYS="always"
MODEL3=3
MODEL4=4
MODEL6=6
DIE_CCX_NUM=2
HIGH_DIE_CCX_NUM=4
BASE_ARRAY_SIZE=64000000
BASE_L3_CACHE_SIZE=128
CCX_BASE_ARRAY_SIZE=4000000
CCX_BASE_L3_CACHE_SIZE=8192
SMT_ON=2
SMT_OFF=1
SOCKETS4=4
# 定义L3级缓存的容量大小(不可修改)
L3_8M=8
L3_16M=16
L3_32M=32
L3_64M=64
L3_128M=128
L3_256M=256
L3_512M=512
L3_1024M=1024
L3_2048M=2048
L3_4096M=4096
L3_8192M=8192
L3_16384M=16384
OPENCC_ENV_READY=1
OPENCC_ENV_CLOSE=0

# 定义stream.c编译参数（可修改）
HYGON_OPENCC_MUTLI_COMPILE_OPTION="-fopenmp -O3 "
#HYGON_OPENCC_MUTLI_COMPILE_OPTION="-mtune=bdver1 -march=bdver1 -Ofast -mcmodel=medium -mp -DNTIMES=30 -DTUNED "
HYGON_OPENCC_SINGLE_COMPILE_OPTION="-O3 "
HYGON_GCC_MUTLI_COMPILE_OPTION="-fopenmp -O3 -mcmodel=large -fpeel-loops -fprefetch-loop-arrays -flto"
HYGON_GCC_SINGLE_COMPILE_OPTION="-O3 -fprefetch-loop-arrays -mcmodel=large"

# 定义采用粒子群优化算法计算过的opt_array_size,相同L3如果已经定义优化过的opt_array_size则优先使用(可修改）
declare -A opt_array_size

# Model 4, L3 Cache 1024M
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_MULTI-$MODEL4-$L3_1024M"]=933919712
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_SINGLE-$MODEL4-$L3_1024M"]=18359544
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_MULTI-$MODEL4-$L3_1024M"]=996009329
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_SINGLE-$MODEL4-$L3_1024M"]=3024881

# Model 4, L3 Cache 512M
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_MULTI-$MODEL4-$L3_512M"]=888255988
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_SINGLE-$MODEL4-$L3_512M"]=10360053
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_MULTI-$MODEL4-$L3_512M"]=350552832
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_SINGLE-$MODEL4-$L3_512M"]=18657161

# Model 6, L2 Cache 256M
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_MULTI-$MODEL6-$L3_256M"]=640373721
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_SINGLE-$MODEL6-$L3_256M"]=8302065
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_MULTI-$MODEL6-$L3_256M"]=682666666
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_SINGLE-$MODEL6-$L3_256M"]=3344312



# Model 3, L3 Cache 128M
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_MULTI-$MODEL3-$L3_128M"]=21960304
opt_array_size["$COMPILER_TYPE_OPENCC-$RUN_TYPE_SINGLE-$MODEL3-$L3_128M"]=10089204
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_MULTI-$MODEL3-$L3_128M"]=192000000
opt_array_size["$COMPILER_TYPE_GCC-$RUN_TYPE_SINGLE-$MODEL3-$L3_128M"]=7188420



##########################################################################################################################
#                               以下为代码正式逻辑部分，不可修改，如需修改务必了解全文逻辑
##########################################################################################################################

# 获取系统信息
cur_path=$(pwd)
lscpu_output=$(lscpu)
model=$(echo "$lscpu_output" | grep '^Model:' | awk '{print $2}')
vendor_id=$(echo "$lscpu_output" | grep '^Vendor ID:' | awk '{print $3}')
sockets=$(echo "$lscpu_output" | grep '^Socket(s):' | awk '{print $2}')
smt_status=$(echo "$lscpu_output" | grep '^Thread(s) per core:' | awk '{print $4}')
numa_nodes=$(echo "$lscpu_output" | grep '^NUMA node(s):' | awk '{print $3}')
opn=$(echo "$lscpu_output" | grep '^Model name:' | awk '{print $5}')
# 获取插了内存的numa node
numactl_info=$(numactl -H)
memory_node_list=""
total_node_memory_cpus=""


for ((i=0; i<numa_nodes; i++)); do
    node_memory_size=$(echo "$numactl_info" | grep "node $i size:" | awk '{print $4}')
    node_memory_cpus=$(echo "$numactl_info" | grep "node $i cpus:")
    if [ $node_memory_size -gt 0 ]; then
        memory_node_list+=" $i"
        total_node_memory_cpus+=" $node_memory_cpus"
    fi
done

echo "NUMA nodes with memory: $memory_node_list"
# 运行环境CPU判断
if [ "$vendor_id" != "$HYGON_VENDOR_ID" ]; then
    echo "Only support running on Hygon CPU"
    exit 0
fi

# 解析输入参数
usage() {
    echo "Usage: $(basename "$0") [OPTIONS]"
    echo "Options:"
    echo " -s SOCKET_ID      Restrict core selection to one socket; -n becomes its core count"
    echo " -n TOTAL_CORES    Limit multi test cores equally across two sockets (2,4,8,16,32,64); default unchanged"
    echo " -h                Show this help message"
    echo " -c COMPILER_TYPE  Specify the compiler type (default: opencc). Options: opencc, gcc"
    echo " -t RUN_TYPE       Specify if the run is single-threaded or multi-threaded (default: multi). Options: multi, single"
    echo " -a ARRAY_SIZE     Set the DSTREAM_ARRAY_SIZE manually (default: 4 times the level 3 cache size). Input type: integer."
}

compiler_type="opencc"
run_type="multi"
mannul_array_size=0
total_core_limit=0
selected_socket=""
opencc_env_status=0
while getopts :c:t:h:a:n:s:?: OPTION; do
    case $OPTION in
    c) compiler_type=$OPTARG ;;
    t) run_type=$OPTARG ;;
    a) mannul_array_size=$OPTARG ;;
    n) total_core_limit=$OPTARG ;;
    s) selected_socket=$OPTARG ;;
    h)
        usage
        exit 0
        ;;
    ?)
        usage
        exit 0
        ;;
    esac
done
if [[ -n "$selected_socket" && "$total_core_limit" == "0" ]]; then
    echo "-s requires an explicit -n core count" >&2; exit 2
fi

# 编译
if [ -e "/opt/setenv_open64.sh" ]; then
    source /opt/setenv_open64.sh 
    opencc_env_status=1
fi

# 设置环境变量
export LIBRARY_PATH=$cur_path/lib:$LIBRARY_PATH
export LD_LIBRARY_PATH=$cur_path/lib:$LD_LIBRARY_PATH

# model3以下线程数和绑核方法相同
if [[ $model -le $MODEL3 ]]; then
    model=$MODEL3
fi

# 创建运行控制参数
run_path="$cur_path/$compiler_type/$compiler_type-$run_type-$model" # 运行文件目录
hugepage_status="always"                                            # 内存大页状态
omp_threads=""                                                      # 多线程测试线程数，和核心序号数量对应
cpulist=""                                                          # openmp绑核CPU序号列表
array_size=0                                                        # stream.c测试数据大小
dntimes=30                                                          # 测试次数

# 根据缓存大小计算array_size
l3_node_cache_size=$(cat /sys/devices/system/cpu/cpu0/cache/index3/size | grep -o '[0-9]*')    # 获取 L3 缓存大小（单位为 KB）
l3_node_cache_unit=$(cat /sys/devices/system/cpu/cpu0/cache/index3/size | grep -o '[A-Za-z]*') # 获取 L3 缓存单位（单位为 KB）
total_l3_node_cache_size=$((l3_node_cache_size * numa_nodes))                                  # 计算每个NUMA节点的L3缓存大小
if [ "$model" -ge "$MODEL4" ]; then                                 
                           # 根据模型计算总L3缓存大小
	if [ "$model" == "$MODEL6" ];then
		total_l3_node_cache_size=$((total_l3_node_cache_size * DIE_CCX_NUM))
		
	else
    	total_l3_node_cache_size=$((total_l3_node_cache_size * HIGH_DIE_CCX_NUM))
	fi
else
    total_l3_node_cache_size=$((total_l3_node_cache_size * DIE_CCX_NUM))
fi
if [ "$l3_node_cache_unit" == "K" ]; then
    total_l3_node_cache_size=$((total_l3_node_cache_size / 1024))
else
    total_l3_node_cache_size=$((total_l3_node_cache_size))
fi

# 单线程的array_size根据CCX L3缓存计算
if [ "$run_type" = "$RUN_TYPE_SINGLE" ];then
    array_size=$((l3_node_cache_size * CCX_BASE_ARRAY_SIZE / CCX_BASE_L3_CACHE_SIZE))
else
    array_size=$((total_l3_node_cache_size * BASE_ARRAY_SIZE / BASE_L3_CACHE_SIZE))
fi

# 优先采用优化过的opt_array_size
if [[ $model -le $MODEL3 ]]; then
    model=$MODEL3
fi
opt_array_size_key="$compiler_type-$run_type-$model-$total_l3_node_cache_size"

echo $opt_array_size_key
if [[ -n ${opt_array_size[$opt_array_size_key]} ]]; then
    array_size=${opt_array_size[$opt_array_size_key]}
else
    echo "Run with default parameters or manually set parameters"
fi


# 支持手动设置测试数组大小参数 优先级：手动设置 > 采用粒子群迭代优化过的array_size > 4倍L3 cache计算得到的array_size
if [[ $mannul_array_size -ne 0 && ("$compiler_type" = "$COMPILER_TYPE_GCC" || $opencc_env_status -eq OPENCC_ENV_READY) ]]; then
    array_size=$mannul_array_size
    echo "Run with manually set parameters"
fi

# 设置运行控制参数
if [ "$compiler_type" = "$COMPILER_TYPE_OPENCC" ]; then
    if [ "$run_type" = "$RUN_TYPE_MULTI" ]; then
        hugepage_status=$HUGEPAGE_STATUS_NEVER
        if [[ $mannul_array_size -ne 0 &&  ($opencc_env_status -eq OPENCC_ENV_READY) ]]; then
            opencc $HYGON_OPENCC_MUTLI_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$array_size -DNTIMES=$dntimes ./$compiler_type/stream.c -o ./$compiler_type/${compiler_type}-multi-${array_size}
        fi
        run_path="$cur_path/$compiler_type/$compiler_type-$run_type-$array_size"

    elif [ "$run_type" = "$RUN_TYPE_SINGLE" ]; then
        hugepage_status=$HUGEPAGE_STATUS_NEVER
        if [[ $mannul_array_size -ne 0 &&  ($opencc_env_status -eq OPENCC_ENV_READY)  ]]; then
            opencc $HYGON_OPENCC_SINGLE_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$array_size -DNTIMES=$dntimes -o ./$compiler_type/${compiler_type}-single-${array_size} ./$compiler_type/stream.c
        fi
        run_path="$cur_path/$compiler_type/$compiler_type-$run_type-$array_size"
        
    else
        echo "Unknown RUN_TYPE Soppurt Options: multi, single"
        exit

    fi
elif [ "$compiler_type" = "$COMPILER_TYPE_GCC" ]; then
    # 检查gcc是否已经安装、环境变量是否配置
    if ! gcc -v >/dev/null 2>&1; then
        echo "error: GCC is not installed. Please install gcc and try again."
        exit 1 
    fi
    # 检查运行类型并编译
    if [ "$run_type" = "$RUN_TYPE_MULTI" ]; then
        hugepage_status=$HUGEPAGE_STATUS_ALWAYS
        gcc $HYGON_GCC_MUTLI_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$array_size -DNTIMES=$dntimes ./$compiler_type/stream.c -o ./$compiler_type/${compiler_type}-multi
    elif [ "$run_type" = "$RUN_TYPE_SINGLE" ]; then
        hugepage_status=$HUGEPAGE_STATUS_NEVER
        gcc $HYGON_GCC_SINGLE_COMPILE_OPTION -DSTREAM_ARRAY_SIZE=$array_size -DNTIMES=$dntimes -o ./$compiler_type/${compiler_type}-single ./$compiler_type/stream.c
    else
        echo "Unknown RUN_TYPE. Supported Options: multi, single"
        exit 1
    fi

    # 设置运行路径
    run_path="$cur_path/$compiler_type/${compiler_type}-${run_type}"
else
    echo "Unknown COMPILER_TYPE Soppurt Options: opencc, gcc"
    exit
fi

# 根据model判断启动的测试线程数和绑核方
if [ $smt_status -eq $SMT_ON ]; then
    echo "warning: The current hyperthread(SMT) is enabled. Advised to disable it in bios and test."
fi
lscpu -e >cpuinfo
i=0
fail_count=0
while true; do
    core_add=$(cat cpuinfo | grep -e ".*:.*:.*:$i " | head -1 | awk '{print $1}')
    core_count=$(cat cpuinfo | grep -e ".*:.*:.*:$i " | wc -l)
    # 兼容lscpu -e在某些操作系统上SMT关闭时的特殊情况(关闭了SMT lscpu -e的编号是0 2 4 6 这种形式)
    if [[ $core_count -eq 0 ]]; then
        fail_count=$(( fail_count + 1 ))
        if [[ $fail_count -lt 2 ]];then 
            let i=$i+1
            continue
        else
            break
        fi
    else
        fail_count=0
    fi
    # 开启了SMT core_count只计算物理核
    if [ $smt_status -eq $SMT_ON ]; then
        core_count=$((core_count / 2))
    fi
    cpulist="$cpulist $core_add "
    # model4一个CCX需要至少启动两个线程
    if [[ $model -ge $MODEL4 ]]; then
        cpulist="$cpulist $((core_add + 1))"
	if [[ $core_count -gt 4  ]];then
		cpulist="$cpulist $((core_add + 2))"
		cpulist="$cpulist $((core_add + 3))"
	fi
    fi
    let i=$i+1
done
rm -f cpuinfo &>/dev/null
# 只有实际有内存的node才启动线程,避免跨numa内存访问
memory_cpulist=""
for cpu_id in $cpulist; do
    if echo "$total_node_memory_cpus" | grep -q "$cpu_id"; then
        memory_cpulist+=" $cpu_id"
    fi
done
omp_threads=$(echo $memory_cpulist | xargs | wc -w)

# User-requested minimal extension: symmetric physical-core reduction.
# Keep the vendor candidate order; add remaining physical cores only when needed.
# No compiler, array-size, benchmark, NUMA memory-policy or OpenMP binding changes.
if [[ "$total_core_limit" != "0" ]]; then
    if [[ "$run_type" != "$RUN_TYPE_MULTI" || "$sockets" != "2" ]]; then
        echo "Core limit requires multi mode on exactly two sockets" >&2
        exit 2
    fi
    case "$total_core_limit" in
        2|4|8|16|32|64) ;;
        *) echo "Core limit must be 2,4,8,16,32,64" >&2; exit 2 ;;
    esac
    if [[ -n "$selected_socket" ]]; then
        case "$selected_socket" in 0|1) ;; *) echo "Socket must be 0 or 1" >&2; exit 2 ;; esac
        per_socket_limit=$total_core_limit
    else
        per_socket_limit=$((total_core_limit / 2))
    fi
    selected_cpus=$(LC_ALL=C lscpu -p=CPU,SOCKET,CORE,NODE | awk -F, \
      -v preferred="$cpulist" -v quota="$per_socket_limit" -v memnodes="$memory_node_list" -v target_socket="$selected_socket" '
      function pick(cpu, sk, key) {
          if (!(cpu in sock)) return
          sk=sock[cpu]; key=sk SUBSEP core[cpu]
          if(target_socket!="" && sk!=target_socket) return
          if (!(node[cpu] in memory) || seen_core[key] || count[sk]>=quota) return
          seen_core[key]=1; count[sk]++; answer=answer " " cpu
      }
      BEGIN { split(memnodes,m,/ +/); for (i in m) if(m[i]!="") memory[m[i]]=1 }
      !/^#/ && NF==4 {
          sock[$1]=$2; core[$1]=$3; node[$1]=$4; all[++num]=$1; sockets[$2]=1
      }
      END {
          n=split(preferred,p,/ +/)
          for(i=1;i<=n;i++) if(p[i]!="") pick(p[i])
          for(i=1;i<=num;i++) pick(all[i])
          if(target_socket!="") {
              if(!(target_socket in sockets) || count[target_socket]!=quota) exit 42
              for(sk in sockets) if(sk!=target_socket && count[sk]!=0) exit 42
          } else {
              ns=0; for(sk in sockets) {ns++; if(count[sk]!=quota) exit 42}
              if(ns!=2) exit 42
          }
          sub(/^ /,"",answer); print answer
      }')
    selection_rc=$?
    if [[ "$selection_rc" != "0" || -z "$selected_cpus" ]]; then
        echo "Cannot select requested physical cores equally on both sockets" >&2
        exit 2
    fi
    cpulist="$selected_cpus"
    memory_cpulist="$selected_cpus"
    omp_threads="$total_core_limit"
    echo "HYGON_SELECTED_SOCKET=${selected_socket:-all}"
    echo "HYGON_TOTAL_CORE_LIMIT=$total_core_limit"
    echo "HYGON_CORES_PER_SOCKET=$per_socket_limit"
    echo "HYGON_SELECTED_CPUS=$selected_cpus"
fi

# 设置内存大页状态
echo $hugepage_status >/sys/kernel/mm/transparent_hugepage/enabled
echo $hugepage_status >/sys/kernel/mm/transparent_hugepage/defrag

# 设置openmp绑核方式
if [ "$run_type" = "$RUN_TYPE_MULTI" ]; then
    if [ "$compiler_type" = "$COMPILER_TYPE_OPENCC" ]; then

        export OMP_NUM_THREADS=$omp_threads
        export O64_OMP_AFFINITY_MAP=$cpulist
        echo "export OMP_NUM_THREADS=$omp_threads"
        echo "export O64_OMP_AFFINITY_MAP=$memory_cpulist"

        echo

    elif [ "$compiler_type" = "$COMPILER_TYPE_GCC" ]; then
        export OMP_NUM_THREADS=$omp_threads
        export GOMP_CPU_AFFINITY=$cpulist
        echo "export OMP_NUM_THREADS=$omp_threads"
        echo "export GO64_OMP_AFFINITY_MAP=$memory_cpulist"

        echo
    else
        echo "Unknown COMPILER_TYPE Soppurt Options: opencc, gcc"
        exit
    fi
fi

# 运行测试
chmod +x opencc/*
chmod +x gcc/*
$run_path
