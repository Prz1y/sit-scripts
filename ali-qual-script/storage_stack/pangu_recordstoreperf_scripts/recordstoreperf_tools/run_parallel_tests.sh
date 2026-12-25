#!/bin/bash
# =============================================================================
# recordstoreperf 多盘并行测试脚本
# -----------------------------------------------------------------------------
# 用法:
#   sudo ./run_parallel_tests.sh [--split] <device1> <device2> [device3 ...]
#
# 示例:
#   # 每盘运行全部 case（默认：全集模式）
#   sudo ./run_parallel_tests.sh 0000:65:00.00 0000:a2:00.00 0000:c3:00.00
#
#   # Case 分片模式: case 均匀分配到各盘，缩短总时长（适合功能验证）
#   sudo ./run_parallel_tests.sh --split 0000:65:00.00 0000:a2:00.00 0000:c3:00.00
#
# 说明:
#   - 默认模式: 每盘跑完整全集（适合性能基线对比）
#   - --split 模式: case 按 round-robin 分给各盘（适合快速功能验证）
#   - 每块盘的日志和结果独立存储在 results/<device>/ 下
#   - run_tests.sh 会为每盘每次 run 准备独立 workdir 和 recordstoreperf 副本，
#     避免多盘并发时 recordstoreperf 固定名称日志互相覆盖
#   - 大页内存需在测试前由人工初始化
#   - 最终汇总所有盘的测试结果
#
# ⚠️ 防中断提示 (测试可能持续数天):
#   由于本脚本运行时间较长, Ctrl+C 或终端超时/SSH断连会导致
#   所有测试子进程被杀 (SIGHUP/SIGINT)。强烈建议使用 tmux 启动:
#
#     tmux new -s perftest                                # 创建会话
#     sudo ./run_parallel_tests.sh 0000:65:00.00 ...      # 运行测试
#     Ctrl+B 然后 D                                    # 安全脱离会话
#     tmux attach -t perftest                             # 重新接入查看进度
#
#   备选方案: nohup ./run_parallel_tests.sh ... > /tmp/parallel.log 2>&1 &
# =============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
PARALLEL_LOG_DIR="${SCRIPT_DIR}/results/parallel_${TIMESTAMP}"
mkdir -p "${PARALLEL_LOG_DIR}"
PARALLEL_LOG="${PARALLEL_LOG_DIR}/parallel_driver.log"

# -----------------------------------------------------------------------------
# 参数解析
# -----------------------------------------------------------------------------
SPLIT_MODE=0

if [ $# -lt 1 ]; then
    echo "错误: 请提供至少一个设备号"
    echo "用法: sudo ./run_parallel_tests.sh [--split] <device1> <device2> [device3 ...]"
    echo "  --split  Case 分片模式: 将 case 均匀分给各盘（适合功能验证）"
    echo "示例: sudo ./run_parallel_tests.sh --split 0000:65:00.00 0000:a2:00.00"
    exit 1
fi

# 解析 --split 参数
if [ "$1" = "--split" ]; then
    SPLIT_MODE=1
    shift
fi

if [ $# -lt 1 ]; then
    echo "错误: 请提供至少一个设备号"
    exit 1
fi

DEVICES=("$@")
DISK_COUNT=${#DEVICES[@]}

# -----------------------------------------------------------------------------
# --split 模式: 获取 case 列表并按 round-robin 分配
# -----------------------------------------------------------------------------
declare -a DISK_CASES   # 每盘的 case 列表 (空格分隔的字符串数组)

if [ "${SPLIT_MODE}" -eq 1 ]; then
    # 从 run_tests.sh --list 获取完整启用 case 列表
    ALL_CASES=()
    while IFS= read -r line; do
        case_name=$(echo "$line" | sed 's/^[[:space:]]*//' | sed 's/[[:space:]]*$//')
        [ -n "$case_name" ] && ALL_CASES+=("$case_name")
    done < <(bash "${SCRIPT_DIR}/run_tests.sh" --list 2>/dev/null | grep -E '^\s+[0-9]')

    TOTAL_CASES=${#ALL_CASES[@]}
    if [ "${TOTAL_CASES}" -eq 0 ]; then
        echo "错误: 无法获取 case 列表, 请确认 run_tests.sh --list 正常运行"
        exit 1
    fi

    # 初始化每盘 case 列表为空
    for ((d = 0; d < DISK_COUNT; d++)); do
        DISK_CASES[$d]=""
    done

    # Round-robin 分配: case 0→盘0, case 1→盘1, ..., case N→盘(N%盘数)
    for ((i = 0; i < TOTAL_CASES; i++)); do
        target_disk=$((i % DISK_COUNT))
        if [ -z "${DISK_CASES[$target_disk]}" ]; then
            DISK_CASES[$target_disk]="${ALL_CASES[$i]}"
        else
            DISK_CASES[$target_disk]="${DISK_CASES[$target_disk]} ${ALL_CASES[$i]}"
        fi
    done
fi

echo "==========================================================" | tee -a "${PARALLEL_LOG}"
echo " 多盘并行测试" | tee -a "${PARALLEL_LOG}"
echo " 盘数:        ${DISK_COUNT}" | tee -a "${PARALLEL_LOG}"
echo " 设备列表:    ${DEVICES[*]}" | tee -a "${PARALLEL_LOG}"
if [ "${SPLIT_MODE}" -eq 1 ]; then
    echo " 运行模式:    Case 分片 (${TOTAL_CASES} cases / ${DISK_COUNT} 盘 ≈ 每盘 $((TOTAL_CASES / DISK_COUNT)) cases)" | tee -a "${PARALLEL_LOG}"
else
    echo " 运行模式:    全集 (每盘跑全部 case)" | tee -a "${PARALLEL_LOG}"
fi
echo " 并行日志:    ${PARALLEL_LOG}" | tee -a "${PARALLEL_LOG}"
echo " 开始时间:    $(date)" | tee -a "${PARALLEL_LOG}"
echo "==========================================================" | tee -a "${PARALLEL_LOG}"

# -----------------------------------------------------------------------------
# 注意: 大页内存 (HugePages) 需在测试前由人工初始化，脚本不再自动配置
# 请确保已执行:
#   mount -t hugetlbfs nodev /dev/hugepages
#   echo <盘数×4096> > /sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages
#   echo never > /sys/kernel/mm/transparent_hugepage/enabled
#   echo never > /sys/kernel/mm/transparent_hugepage/defrag
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# 并行启动各盘测试 (每盘绑定不同 CPU 核)
# -----------------------------------------------------------------------------
declare -a PIDS=()
declare -a PER_DISK_LOGS=()

# 每盘分配 1 个 CPU 核 (可通过 CORES_PER_DISK 环境变量调整)
CORES_PER_DISK=${CORES_PER_DISK:-1}

echo " [CPU 绑核] 每盘分配 ${CORES_PER_DISK} 个核, 共需 $((CORES_PER_DISK * DISK_COUNT)) 核" | tee -a "${PARALLEL_LOG}"

# --split 模式下打印分片计划
if [ "${SPLIT_MODE}" -eq 1 ]; then
    echo "" | tee -a "${PARALLEL_LOG}"
    echo " [分片计划]" | tee -a "${PARALLEL_LOG}"
    for ((d = 0; d < DISK_COUNT; d++)); do
        # 计算该盘分到的 case 数
        local_cases=(${DISK_CASES[$d]})
        echo "   盘${d} (${DEVICES[$d]}): ${#local_cases[@]} cases → ${DISK_CASES[$d]}" | tee -a "${PARALLEL_LOG}"
    done
    echo "" | tee -a "${PARALLEL_LOG}"
fi

disk_idx=0
for device in "${DEVICES[@]}"; do
    per_disk_log="${PARALLEL_LOG_DIR}/${device//[:.]/_}.log"
    PER_DISK_LOGS+=("${per_disk_log}")

    # 计算 CPU mask: 每盘占 CORES_PER_DISK 个连续核
    # 盘 0 → core 0..(C-1), 盘 1 → core C..(2C-1), ...
    start_core=$((disk_idx * CORES_PER_DISK))
    # 构建 hex mask: 连续 CORES_PER_DISK 位从 start_core 开始
    mask=0
    for ((c = start_core; c < start_core + CORES_PER_DISK; c++)); do
        mask=$((mask | (1 << c)))
    done
    cpu_mask=$(printf "0x%x" ${mask})

    echo " [并行] 启动设备 ${device} (CPU mask: ${cpu_mask}, cores ${start_core}-$((start_core + CORES_PER_DISK - 1)))..." | tee -a "${PARALLEL_LOG}"

    # 每个盘启动一个独立的 run_tests.sh；run_tests 内部会为每盘每次 run 隔离 workdir/recordstoreperf 副本
    # PERF_CPU_MASK 让 _common.sh 自动注入 --perf_cs_IOThreadBindCpuId=<cpu-id> 与 --core_mask=<hex-bitmap>
    if [ "${SPLIT_MODE}" -eq 1 ]; then
        # 分片模式: 传入该盘分配到的 case 子集
        PERF_CPU_MASK="${cpu_mask}" \
            bash "${SCRIPT_DIR}/run_tests.sh" "${device}" ${DISK_CASES[$disk_idx]} > "${per_disk_log}" 2>&1 &
    else
        # 全集模式: 不传 case 参数, 跑全部
        PERF_CPU_MASK="${cpu_mask}" \
            bash "${SCRIPT_DIR}/run_tests.sh" "${device}" > "${per_disk_log}" 2>&1 &
    fi
    PIDS+=($!)

    echo " [并行]   PID=${!}, 日志: ${per_disk_log}" | tee -a "${PARALLEL_LOG}"

    disk_idx=$((disk_idx + 1))
done

echo "" | tee -a "${PARALLEL_LOG}"
echo " [并行] 所有 ${DISK_COUNT} 盘已启动, 等待完成..." | tee -a "${PARALLEL_LOG}"
echo " [并行] 可用 'tail -f ${PARALLEL_LOG_DIR}/<device>.log' 实时查看各盘进度" | tee -a "${PARALLEL_LOG}"
echo "" | tee -a "${PARALLEL_LOG}"

# -----------------------------------------------------------------------------
# 等待所有盘完成并收集结果
# -----------------------------------------------------------------------------
declare -a EXIT_CODES=()

for i in "${!PIDS[@]}"; do
    wait "${PIDS[$i]}"
    EXIT_CODES+=($?)
done

# -----------------------------------------------------------------------------
# 汇总
# -----------------------------------------------------------------------------
echo "" | tee -a "${PARALLEL_LOG}"
echo "==========================================================" | tee -a "${PARALLEL_LOG}"
echo " 多盘并行测试汇总" | tee -a "${PARALLEL_LOG}"
echo " 结束时间: $(date)" | tee -a "${PARALLEL_LOG}"
echo "==========================================================" | tee -a "${PARALLEL_LOG}"

all_pass=true
for i in "${!DEVICES[@]}"; do
    device="${DEVICES[$i]}"
    rc="${EXIT_CODES[$i]}"
    log="${PER_DISK_LOGS[$i]}"

    if [ "${rc}" -eq 0 ]; then
        status="FINISHED"
    else
        status="FAIL (rc=${rc})"
        all_pass=false
    fi

    echo " [${status}] ${device}" | tee -a "${PARALLEL_LOG}"

    # 从各盘日志中提取失败明细
    if [ "${rc}" -ne 0 ]; then
        echo "         失败详情:" | tee -a "${PARALLEL_LOG}"
        grep -E '^ \[FAIL\]' "${log}" 2>/dev/null | while IFS= read -r line; do
            echo "           ${line}" | tee -a "${PARALLEL_LOG}"
        done
    fi
done

echo "" | tee -a "${PARALLEL_LOG}"
echo "==========================================================" | tee -a "${PARALLEL_LOG}"
echo " 总盘数: ${DISK_COUNT}" | tee -a "${PARALLEL_LOG}"
echo " 各盘独立日志: ${PARALLEL_LOG_DIR}/" | tee -a "${PARALLEL_LOG}"
echo " 各盘详细结果: results/<device>/master_<timestamp>/" | tee -a "${PARALLEL_LOG}"
echo "==========================================================" | tee -a "${PARALLEL_LOG}"

if [ "${all_pass}" = true ]; then
    echo "" | tee -a "${PARALLEL_LOG}"
    echo " 全部测试完成!" | tee -a "${PARALLEL_LOG}"
    exit 0
else
    echo "" | tee -a "${PARALLEL_LOG}"
    echo " 存在失败盘, 请检查对应日志" | tee -a "${PARALLEL_LOG}"
    exit 1
fi
