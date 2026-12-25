#!/bin/bash
# ==============================================================================
# 合并压力测试脚本: 整机压力测试 + FIO硬盘性能稳定性测试
# 适用: MR9560-8i RAID 控制器下的 SSD 48H 压力测试
# ==============================================================================
set -o pipefail

# ==============================================================================
# 可调参数 (dry run 时通过 sed 修改, 正式测试使用默认值)
# ==============================================================================
TEST_DURATION="48h"
FIO_RUNTIME="2h"
FIO_ROUNDS=6                           # 6轮 x 4模型x2h = 48h
MEM_PERCENT=90
STRESS_CPU=4
DATA_DISK="sda"
RATE_CHECK_INTERVAL=600                # 速率协商检查间隔(秒)
TEMP_CHECK_INTERVAL=14400              # BMC温度采集间隔(秒), 4小时
NMON_INTERVAL=60
FIO_IODEPTH_SEQ=64
FIO_IODEPTH_RAND=32
FIO_NUMJOBS_SEQ=1
FIO_NUMJOBS_RAND=2

# ==============================================================================
# 路径
# ==============================================================================
OUTPUT_BASE="/tmp/stress_test_48h"
DIR_STRESS="${OUTPUT_BASE}/01_整机压力测试"
DIR_FIO_OVERVIEW="${OUTPUT_BASE}/02_压力测试_FIO"
DIR_FIO_DETAIL="${OUTPUT_BASE}/03_SATA_SAS_性能稳定性测试"
LOCK_FILE="/tmp/.stress_merged_test.lock"
PID_FILE="/tmp/.stress_merged_test.pids"

# ==============================================================================
# 辅助函数
# ==============================================================================
_log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${OUTPUT_BASE}/test.log"
}

_err() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] $*" | tee -a "${OUTPUT_BASE}/test.log" >&2
}

_die() {
    _err "$*"
    _cleanup
    exit 1
}

_cleanup() {
    _log "Cleaning up test processes..."
    if [ -f "${PID_FILE}" ]; then
        while read -r _pid; do
            [ -n "$_pid" ] && kill -TERM "$_pid" 2>/dev/null
        done < "${PID_FILE}"
        rm -f "${PID_FILE}"
    fi
    # 确保杀掉所有fio
    pkill -9 fio 2>/dev/null || true
    rm -f "${LOCK_FILE}"
}

_trap_cleanup() {
    _log "Signal received, stopping tests..."
    _cleanup
    _log "Test interrupted."
    exit 1
}

trap _trap_cleanup INT TERM HUP

# ==============================================================================
# 初始化
# ==============================================================================
_pre_test_init() {
    _log "========== Pre-test Initialization =========="

    # 检查工具
    _log "Checking required tools..."
    local tools=(stress fio nmon ipmitool bc lsscsi)
    local missing=""
    for t in "${tools[@]}"; do
        if ! which "$t" >/dev/null 2>&1; then
            missing="$missing $t"
        fi
    done
    if [ -n "$missing" ]; then
        _die "Missing tools:${missing}"
    fi
    _log "All tools available."

    # 创建目录结构
    _log "Creating output directories..."
    mkdir -p "${DIR_STRESS}/结果3_nmon"
    mkdir -p "${DIR_STRESS}/结果4_BMC温度"
    mkdir -p "${DIR_STRESS}/结果5_测试日志"
    mkdir -p "${DIR_STRESS}/结果6_系统日志"
    mkdir -p "${DIR_FIO_DETAIL}"

    # 硬件信息
    _log "Collecting hardware info..."
    lsscsi 2>&1 | tee "${DIR_FIO_DETAIL}/lsscsi.log"
    dmidecode -t memory 2>/dev/null | grep -E "Size:|Type:|Speed:" | grep -v "No Module" > "${OUTPUT_BASE}/memory_info.txt"
    lsblk -o NAME,TYPE,SIZE,MODEL,TRAN 2>/dev/null > "${OUTPUT_BASE}/disk_info.txt"

    # 验证数据盘
    if [ ! -b "/dev/${DATA_DISK}" ]; then
        _die "Data disk /dev/${DATA_DISK} not found!"
    fi
    _log "Data disk /dev/${DATA_DISK} confirmed."

    # 计算内存
    local mem_total_kb=$(grep MemTotal /proc/meminfo | awk '{print $2}')
    local mem_gb=$((mem_total_kb / 1024 / 1024))
    local stress_mem_mb=$((mem_total_kb * MEM_PERCENT / 100 / 1024))
    _log "Memory total: ${mem_gb}Gi, stress target: ${stress_mem_mb}M (${MEM_PERCENT}%)"

    # 记录总核数
    local cpu_total=$(nproc)
    _log "CPU total cores: ${cpu_total}, stress CPU workers: ${STRESS_CPU}"

    # 结果1: 记录测试开始时间
    echo "Test start time: $(date '+%Y-%m-%d %H:%M:%S')" > "${DIR_STRESS}/结果1_测试时间.txt"
    echo "Expected duration: ${TEST_DURATION}" >> "${DIR_STRESS}/结果1_测试时间.txt"
    _log "Result 1: Test start time recorded."

    # 结果2: 关闭swap
    _log "Turning off swap..."
    swapoff -a 2>&1 | tee -a "${DIR_STRESS}/结果2_swap状态.txt"
    echo "" >> "${DIR_STRESS}/结果2_swap状态.txt"
    echo "Swap status after swapoff:" >> "${DIR_STRESS}/结果2_swap状态.txt"
    free -h 2>/dev/null | grep -i swap >> "${DIR_STRESS}/结果2_swap状态.txt"
    _log "Result 2: Swap status recorded."

    # 清除系统日志
    _log "Clearing system logs..."
    dmesg -C 2>/dev/null || true
    echo "dmesg cleared at $(date)" > "${DIR_STRESS}/结果6_系统日志/dmesg_before.txt"
    dmesg 2>/dev/null >> "${DIR_STRESS}/结果6_系统日志/dmesg_before.txt"

    if [ -f /var/log/messages ]; then
        cp /var/log/messages "${DIR_STRESS}/结果6_系统日志/messages_before.txt"
        : > /var/log/messages 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        cp /var/log/syslog "${DIR_STRESS}/结果6_系统日志/messages_before.txt"
        : > /var/log/syslog 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl -b --no-pager > "${DIR_STRESS}/结果6_系统日志/messages_before.txt" 2>&1 || true
    fi

    if [ -f /var/log/mcelog ]; then
        cp /var/log/mcelog "${DIR_STRESS}/结果6_系统日志/mcelog_before.txt" 2>/dev/null || true
        : > /var/log/mcelog 2>/dev/null || true
    fi

    # 清除 BMC SEL
    ipmitool sel clear 2>&1 | tee -a "${OUTPUT_BASE}/test.log" || true

    # 采集 BMC SEL 初始状态 (已清除)
    ipmitool sel list 2>&1 | head -20 > "${DIR_STRESS}/结果6_系统日志/bmc_sel_before.txt"

    _log "System logs cleared."

    # 初始 SMART 采集 (RAID模式下可能不可用，记录尝试结果)
    _log "Collecting initial SMART info..."
    smartctl -i /dev/${DATA_DISK} 2>&1 > "${DIR_FIO_DETAIL}/smart_initial.txt" || true

    # 初始 BMC 温度 (结果4)
    _log "Collecting initial BMC temperature..."
    ipmitool sdr type Temperature 2>&1 | tee "${DIR_STRESS}/结果4_BMC温度/bmc_temp_before.txt"
    echo "" >> "${DIR_STRESS}/结果4_BMC温度/bmc_temp_before.txt"
    echo "Collected at: $(date '+%Y-%m-%d %H:%M:%S')" >> "${DIR_STRESS}/结果4_BMC温度/bmc_temp_before.txt"

    # 写入全局变量供后续使用
    echo "STRESS_MEM_MB=${stress_mem_mb}" > /tmp/.stress_test_vars
    echo "CPU_TOTAL=${cpu_total}" >> /tmp/.stress_test_vars
    echo "FIO_RUNTIME_SEC=$(echo "${FIO_RUNTIME}" | sed 's/h/*3600/; s/m/*60/; s/s//' | bc)" >> /tmp/.stress_test_vars
}

# ==============================================================================
# Stress 压力测试 (后台)
# ==============================================================================
_start_stress() {
    _log "Starting stress (memory) test..."
    local log_file="${DIR_STRESS}/结果5_测试日志/stress.log"
    source /tmp/.stress_test_vars 2>/dev/null

    stress --vm 1 --vm-bytes "${STRESS_MEM_MB}M" \
        --cpu "${STRESS_CPU}" \
        --timeout "${TEST_DURATION}" \
        -v > "${log_file}" 2>&1 &
    local pid=$!
    echo "stress:${pid}" >> "${PID_FILE}"
    _log "Stress started (PID: ${pid}), log: ${log_file}"
}

# ==============================================================================
# nmon 监控 (后台)
# ==============================================================================
_start_nmon() {
    _log "Starting nmon monitoring..."
    local total_sec=$(echo "${TEST_DURATION}" | sed 's/h/*3600/; s/m/*60/; s/s//' | bc)
    local count=$(( total_sec / NMON_INTERVAL ))
    [ "$count" -lt 2 ] && count=10

    nmon -f -s "${NMON_INTERVAL}" -c "${count}" -t -m "${DIR_STRESS}/结果3_nmon/" > /dev/null 2>&1 &
    local pid=$!
    echo "nmon:${pid}" >> "${PID_FILE}"
    _log "nmon started (PID: ${pid}), interval=${NMON_INTERVAL}s, count=${count}"
}

# ==============================================================================
# BMC 定时采温 (后台)
# ==============================================================================
_start_bmc_monitor() {
    _log "Starting BMC temperature monitor..."
    local total_sec=$(echo "${TEST_DURATION}" | sed 's/h/*3600/; s/m/*60/; s/s//' | bc)
    local bmc_dir="${DIR_STRESS}/结果4_BMC温度"

    (
        local elapsed=0
        while [ "${elapsed}" -lt "${total_sec}" ]; do
            sleep "${TEMP_CHECK_INTERVAL}"
            elapsed=$((elapsed + TEMP_CHECK_INTERVAL))
            ipmitool sdr type Temperature 2>&1 > "${bmc_dir}/bmc_temp_t${elapsed}s.txt"
            echo "Collected at: $(date '+%Y-%m-%d %H:%M:%S')" >> "${bmc_dir}/bmc_temp_t${elapsed}s.txt"
        done
    ) &
    local pid=$!
    echo "bmc_mon:${pid}" >> "${PID_FILE}"
    _log "BMC monitor started (PID: ${pid}), interval=${TEMP_CHECK_INTERVAL}s"
}

# ==============================================================================
# 速率为定期检查 (后台, 持续)
# ==============================================================================
_start_rate_checker() {
    _log "Starting rate/link speed checker (every ${RATE_CHECK_INTERVAL}s)..."
    local rate_log="${DIR_FIO_DETAIL}/rate_check.log"
    local total_sec=$(echo "${TEST_DURATION}" | sed 's/h/*3600/; s/m/*60/; s/s//' | bc)

    (
        local elapsed=0
        while [ "${elapsed}" -lt "${total_sec}" ]; do
            sleep "${RATE_CHECK_INTERVAL}"
            elapsed=$((elapsed + RATE_CHECK_INTERVAL))
            echo "===== Rate check at $(date) (elapsed=${elapsed}s) =====" >> "${rate_log}"
            # 使用 lsscsi 和 smartctl 获取链路信息
            lsscsi -t 2>&1 | grep -i "${DATA_DISK}" >> "${rate_log}"
            echo "" >> "${rate_log}"
        done
    ) &
    local pid=$!
    echo "rate_check:${pid}" >> "${PID_FILE}"
    _log "Rate checker started (PID: ${pid}), interval=${RATE_CHECK_INTERVAL}s"
}

# ==============================================================================
# FIO 性能测试 (前台主循环, 跑 N 轮)
# ==============================================================================
_run_fio_tests() {
    _log "========== Starting FIO Performance Tests =========="
    source /tmp/.stress_test_vars 2>/dev/null

    local fio_runtime="${FIO_RUNTIME}"
    local disk="/dev/${DATA_DISK}"

    # 定义4个测试模型: name rw bs numjobs iodepth
    local -a models=(
        "01_seq_read_128k:read:128k:${FIO_NUMJOBS_SEQ}:${FIO_IODEPTH_SEQ}"
        "02_seq_write_128k:write:128k:${FIO_NUMJOBS_SEQ}:${FIO_IODEPTH_SEQ}"
        "03_rand_read_4k:randread:4k:${FIO_NUMJOBS_RAND}:${FIO_IODEPTH_RAND}"
        "04_rand_write_4k:randwrite:4k:${FIO_NUMJOBS_RAND}:${FIO_IODEPTH_RAND}"
    )

    for round in $(seq 1 "${FIO_ROUNDS}"); do
        _log "---------- Round ${round}/${FIO_ROUNDS} ----------"

        for model_def in "${models[@]}"; do
            IFS=':' read -r model_name rw_mode bs_size nj iod <<< "$model_def"

            local model_dir="${DIR_FIO_DETAIL}/round_${round}/${model_name}"
            mkdir -p "${model_dir}"

            _log "  Round ${round} / ${model_name}: rw=${rw_mode}, bs=${bs_size}, numjobs=${nj}, iodepth=${iod}, runtime=${fio_runtime}"

            # 模型前: dmesg 快照
            dmesg > "${model_dir}/dmesg_before.txt" 2>/dev/null || true

            # 模型前: BMC SEL 快照
            ipmitool sel list 2>&1 | head -10 > "${model_dir}/bmc_sel_before.txt" || true

            # 执行 fio (ioengine=libaio 用于 SSD/RAID)
            local fio_prefix="${model_dir}/fio_${model_name}"
            fio --name="${model_name}" \
                --filename="${disk}" \
                --ioengine=libaio \
                --rw="${rw_mode}" \
                --bs="${bs_size}" \
                --numjobs="${nj}" \
                --iodepth="${iod}" \
                --direct=1 \
                --time_based \
                --runtime="${fio_runtime}" \
                --output-format=json \
                --output="${fio_prefix}.json" \
                --write_bw_log="${fio_prefix}_bw" \
                --write_iops_log="${fio_prefix}_iops" \
                --write_lat_log="${fio_prefix}_lat" \
                --log_avg_msec=1000 \
                --group_reporting \
                2>"${fio_prefix}_stderr.log" | tee "${fio_prefix}.log"

            local fio_ec=$?
            _log "  FIO exit code: ${fio_ec}"

            # 模型后: dmesg 快照
            dmesg > "${model_dir}/dmesg_after.txt" 2>/dev/null || true
            ipmitool sel list 2>&1 | head -10 > "${model_dir}/bmc_sel_after.txt" || true

            # 检查 dmesg 是否有异常
            if dmesg 2>/dev/null | grep -qiE "error|fail|warn"; then
                _log "  dmesg has potential issues after ${model_name}"
                dmesg 2>/dev/null > "${model_dir}/dmesg_${model_name}_$(date +%Y%m%d_%H%M%S).txt"
            fi

            # 从 fio json 提取汇总信息
            if [ -f "${fio_prefix}.json" ]; then
                python3 -c "
import json, sys
try:
    with open('${fio_prefix}.json') as f:
        data = json.load(f)
    jobs = data.get('jobs', [])
    for j in jobs:
        r = j.get('read', {})
        w = j.get('write', {})
        read_iops = r.get('iops', 'N/A')
        read_bw = r.get('bw_bytes', 0)
        read_lat = r.get('lat_ns', {}).get('mean', 0)
        write_iops = w.get('iops', 'N/A')
        write_bw = w.get('bw_bytes', 0)
        write_lat = w.get('lat_ns', {}).get('mean', 0)
        print(f\"Read  IOPS={read_iops}, BW={read_bw/1024/1024:.1f}MB/s, LAT_mean={read_lat/1000:.1f}us\")
        print(f\"Write IOPS={write_iops}, BW={write_bw/1024/1024:.1f}MB/s, LAT_mean={write_lat/1000:.1f}us\")
except Exception as e:
    print(f'Error parsing JSON: {e}', file=sys.stderr)
    sys.exit(0)
" 2>/dev/null > "${model_dir}/fio_summary.txt" || true
            fi

            _log "  ${model_name} completed."
        done
        _log "Round ${round} completed."
    done
    _log "========== All FIO rounds completed =========="
}

# ==============================================================================
# 后置收集
# ==============================================================================
_post_test_collect() {
    _log "========== Post-test Collection =========="

    # 最终 BMC 温度
    _log "Collecting final BMC temperature..."
    ipmitool sdr type Temperature 2>&1 | tee "${DIR_STRESS}/结果4_BMC温度/bmc_temp_after.txt"
    echo "" >> "${DIR_STRESS}/结果4_BMC温度/bmc_temp_after.txt"
    echo "Collected at: $(date '+%Y-%m-%d %H:%M:%S')" >> "${DIR_STRESS}/结果4_BMC温度/bmc_temp_after.txt"

    # 最终 SMART (RAID模式下可能不可用)
    _log "Collecting final SMART info..."
    smartctl -i /dev/${DATA_DISK} 2>&1 > "${DIR_FIO_DETAIL}/smart_final.txt" || true

    # 系统日志 (结果6)
    _log "Collecting system logs..."
    dmesg 2>/dev/null > "${DIR_STRESS}/结果6_系统日志/dmesg_after.txt"

    if [ -f /var/log/messages ]; then
        cp /var/log/messages "${DIR_STRESS}/结果6_系统日志/messages_after.txt" 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        cp /var/log/syslog "${DIR_STRESS}/结果6_系统日志/messages_after.txt" 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl -b --no-pager > "${DIR_STRESS}/结果6_系统日志/messages_after.txt" 2>&1 || true
    fi
    if [ -f /var/log/mcelog ]; then
        cp /var/log/mcelog "${DIR_STRESS}/结果6_系统日志/mcelog_after.txt" 2>/dev/null || true
    fi

    ipmitool sel list 2>&1 | head -100 > "${DIR_STRESS}/结果6_系统日志/bmc_sel_after.txt"

    # FIO 总体汇总日志
    local fio_log="${DIR_FIO_OVERVIEW}/fio_48h_main.log"
    {
        echo "FIO test summary at $(date)"
        echo ""
        echo "=== FIO Summary per round/model ==="
        find "${DIR_FIO_DETAIL}" -name "fio_summary.txt" | sort | while read f; do
            echo "--- $f ---"
            cat "$f" 2>/dev/null
            echo ""
        done
    } > "${fio_log}" 2>/dev/null

    # 测试结束时间
    echo "Test end time: $(date '+%Y-%m-%d %H:%M:%S')" >> "${DIR_STRESS}/结果1_测试时间.txt"
    _log "Test completed at $(date)"
}

# ==============================================================================
# Main
# ==============================================================================
main() {
    # 防重入
    if [ -f "${LOCK_FILE}" ]; then
        echo "Another test instance is running. Remove ${LOCK_FILE} to force restart."
        exit 1
    fi
    touch "${LOCK_FILE}"

    mkdir -p "${OUTPUT_BASE}"
    _log "========== Merged Stress + FIO Test =========="
    _log "Test duration: ${TEST_DURATION}, FIO rounds: ${FIO_ROUNDS}"
    _log "Data disk: /dev/${DATA_DISK}"
    _log "Output: ${OUTPUT_BASE}"

    _pre_test_init

    _start_nmon &
    _start_bmc_monitor &
    _start_rate_checker &
    sleep 2

    _start_stress &
    sleep 2

    # FIO 前台运行, 跑完所有轮次
    _run_fio_tests

    # 等后台进程结束
    _log "Waiting for background processes to finish..."
    wait 2>/dev/null || true

    _post_test_collect

    _cleanup
    _log "========== Test Complete =========="
    _log "Output: ${OUTPUT_BASE}"
}

main "$@"
