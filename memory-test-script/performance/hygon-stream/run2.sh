#!/bin/bash
#Prz1y moded ver - 可以使用 ./run2.sh -n 核心数量 进行单独测试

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
HYGON_OPENCC_SINGLE_COMPILE_OPTION="-O3 "
HYGON_GCC_MUTLI_COMPILE_OPTION="-fopenmp -O3 -mcmodel=large -fpeel-loops -fprefetch-loop-arrays -flto"
HYGON_GCC_SINGLE_COMPILE_OPTION="-O3 -fprefetch-loop-arrays -mcmodel=large"

# 定义采用粒子群优化算法计算过的opt_array_size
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
#                               以下为代码正式逻辑部分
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
    echo " -h                Show this help message"
    echo " -c COMPILER_TYPE  Specify the compiler type (default: opencc). Options: opencc, gcc"
    echo " -t RUN_TYPE       Specify if the run is single-threaded or multi-threaded (default: multi). Options: multi, single"
    echo " -a ARRAY_SIZE     Set the DSTREAM_ARRAY_SIZE manually (default: 4 times the level 3 cache size). Input type: integer."
    echo " -n THREADS        Specify the number of threads (default: auto-detected)."
}

compiler_type="opencc"
run_type="multi"
mannul_array_size=0
manual_threads=0
opencc_env_status=0
while getopts :c:t:h:a:n:?: OPTION; do
    case $OPTION in
    c) compiler_type=$OPTARG ;;
    t) run_type=$OPTARG ;;
    a) mannul_array_size=$OPTARG ;;
    n) manual_threads=$OPTARG ;;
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

# 支持手动设置测试数组大小参数
if [[ $mannul_array_size -ne 0 && ("$compiler_type" = "$COMPILER_TYPE_GCC" || $opencc_env_status -eq OPENCC_ENV_READY) ]]; then
    array_size=$mannul_array_size
    echo "Run with manually set parameters"
fi

# 设置运行控制参数（编译部分）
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
    if ! gcc -v >/dev/null 2>&1; then
        echo "error: GCC is not installed. Please install gcc and try again."
        exit 1 
    fi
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
    run_path="$cur_path/$compiler_type/${compiler_type}-${run_type}"
else
    echo "Unknown COMPILER_TYPE Soppurt Options: opencc, gcc"
    exit
fi

# 根据model判断启动的测试线程数和绑核方法
if [ $smt_status -eq $SMT_ON ]; then
    echo "warning: The current hyperthread(SMT) is enabled. Advised to disable it in bios and test."
fi
lscpu -e >cpuinfo
i=0
fail_count=0
while true; do
    core_add=$(cat cpuinfo | grep -e ".*:.*:.*:$i " | head -1 | awk '{print $1}')
    core_count=$(cat cpuinfo | grep -e ".*:.*:.*:$i " | wc -l)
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
    if [ $smt_status -eq $SMT_ON ]; then
        core_count=$((core_count / 2))
    fi
    cpulist="$cpulist $core_add "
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
memory_cpulist=""
for cpu_id in $cpulist; do
    if echo "$total_node_memory_cpus" | grep -q "$cpu_id"; then
        memory_cpulist+=" $cpu_id"
    fi
done

# -----------------------------------------------------------------------------------------
# 新增逻辑：根据NUMA节点数量选择 轮询模式 或 顺序模式
# -----------------------------------------------------------------------------------------
if [[ $manual_threads -gt 0 && "$run_type" == "$RUN_TYPE_MULTI" ]]; then
    max_cores=$(echo $memory_cpulist | xargs | wc -w)
    # 计算有内存的NUMA节点数量
    memory_node_count=$(echo $memory_node_list | wc -w)

    if [[ $manual_threads -le $max_cores ]]; then
        
        # 场景 A: 多节点 (NUMA ON) -> 使用轮询 (Interleave)
        if [[ $memory_node_count -gt 1 ]]; then
            # 1. 获取 CPU 到 Node 的映射
            cpu_node_map=$(lscpu -e=CPU,NODE | grep -v NODE)
            
            # 2. 分组入队
            declare -A node_queues
            for cpu in $memory_cpulist; do
                node=$(echo "$cpu_node_map" | awk -v c="$cpu" '$1==c {print $2}')
                if [[ -n "$node" ]]; then
                    node_queues[$node]="${node_queues[$node]} $cpu"
                fi
            done
            
            # 3. 轮询提取 (修复了之前的字符串处理Bug)
            new_cpulist=""
            count=0
            while [ $count -lt $manual_threads ]; do
                selected_in_round=0
                for node in $memory_node_list; do
                    current_queue=${node_queues[$node]}
                    # 提取第一个
                    cpu=$(echo $current_queue | awk '{print $1}')
                    
                    if [[ -n "$cpu" ]]; then
                        new_cpulist="$new_cpulist $cpu"
                        # 移除第一个 (更安全的方式)
                        node_queues[$node]=$(echo $current_queue | awk '{$1=""; print $0}' | xargs)
                        
                        count=$((count + 1))
                        selected_in_round=1
                        if [ $count -ge $manual_threads ]; then break; fi
                    fi
                done
                if [ $selected_in_round -eq 0 ]; then break; fi
            done
            memory_cpulist=$(echo $new_cpulist | xargs)
            echo "Run with manually set threads: $manual_threads (NUMA Interleaved Strategy)"

        # 场景 B: 单节点 (NUMA OFF 或 单路) -> 使用顺序截取 (Sequential)
        else
            memory_cpulist=$(echo $memory_cpulist | awk -v n=$manual_threads '{for(i=1;i<=n;i++) printf $i" "; print ""}')
            echo "Run with manually set threads: $manual_threads (Sequential/Single-Node Strategy)"
        fi

        echo "Selected CPUs: $memory_cpulist"
    else
        echo "Warning: Specified threads ($manual_threads) exceed available cores ($max_cores). Using max available."
    fi
fi
# -----------------------------------------------------------------------------------------

omp_threads=$(echo $memory_cpulist | xargs | wc -w)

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