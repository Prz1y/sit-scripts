#!/bin/bash
#
# NVMe: OS下通过工具进行FW升降级测试 (带IO)
# 用例要求:
#   Step 1-2: 插入硬盘, 上电进入OS, 安装FW工具, 上传FW文件, 记录初始Smart
#   Step 3: 查询FW版本
#   Step 4: 预处理 - format + 顺序写两遍
#   Step 5: fio随机写 (BS=4K, numjobs=4, QD=32), 500ms记录一次带宽/IOPS/延时
#   Step 6: 写IO过程中升级FW, 记录升级开始及完成时间
#   Step 7: 停止IO, 检查FW版本
#   Step 8: fio随机读 (BS=4K, numjobs=4, QD=32), 500ms记录一次带宽/IOPS/延时
#   Step 9: 读IO过程中降级FW, 记录降级开始及完成时间
#   Step 10: 停止IO, 检查FW版本
#   Step 11: 重复步骤4-10共10轮, 观察性能变化 (500ms打点, 1000点, 500s)
#   Step 12: 收集smart
#
# Usage: ./nvme_fw_upgrade_downgrade_with_io.sh [--dryrun]

set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
RESULT_DIR="${SCRIPT_DIR}/fw_upgrade_downgrade_with_io_result"
LOG="${RESULT_DIR}/run_log.txt"
CSV="${RESULT_DIR}/fw_test_result.csv"

# FW files directory
FW_DIR="${SCRIPT_DIR}/../FW"
FW_D3A00003="${FW_DIR}/D3A00003_release_CTC_perf.image"
FW_D3A00004="${FW_DIR}/D3A00004_release_CTC_perf.image"

# Tools
NVME=$(which nvme)
FIO=$(which fio)
IOSTAT=$(which iostat)

DRYRUN="${1:-}"
ROUNDS=10
FW_WAIT=10

# ---- helpers ----

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG}"
}

get_fw_ver() {
    local dev="$1"
    ${NVME} id-ctrl "/dev/${dev}" 2>/dev/null | grep "^fr " | awk -F':' '{print $NF}' | tr -d ' \t\n\r'
}

get_model() {
    local dev="$1"
    ${NVME} id-ctrl "/dev/${dev}" 2>/dev/null | grep "^mn " | sed 's/^[^:]*:[[:space:]]*//' | tr -d '\n\r'
}

get_serial() {
    local dev="$1"
    ${NVME} id-ctrl "/dev/${dev}" 2>/dev/null | grep "^sn " | sed 's/^[^:]*:[[:space:]]*//' | tr -d '\n\r'
}

collect_smart() {
    local dev="$1" outfile="$2"
    ${NVME} smart-log "/dev/${dev}" > "${outfile}" 2>&1 || true
}

collect_dmesg() {
    local outfile="$1" tag="$2"
    echo "=== dmesg [${tag}] ===" > "${outfile}"
    dmesg -T 2>/dev/null | tail -100 >> "${outfile}" || dmesg | tail -100 >> "${outfile}"
}

# FW update: download + commit
fw_update() {
    local dev="$1" fw_file="$2" rd="$3"
    local fw_log="${rd}/fw_update.log"
    local name
    name=$(basename "$dev")

    log_msg "[${name}] Starting FW download: $(basename "${fw_file}")"
    local t_start
    t_start=$(date '+%Y-%m-%d %H:%M:%S')
    local t_start_epoch
    t_start_epoch=$(date +%s)

    ${NVME} fw-download "/dev/${name}" -f "${fw_file}" >> "${fw_log}" 2>&1
    local dl_rc=$?
    if [ ${dl_rc} -ne 0 ]; then
        log_msg "[${name}] ERROR: fw-download failed, rc=${dl_rc}"
        return 1
    fi

    ${NVME} fw-commit "/dev/${name}" -s 1 -a 3 >> "${fw_log}" 2>&1
    local commit_rc=$?
    if [ ${commit_rc} -ne 0 ]; then
        log_msg "[${name}] fw-commit -a 3 failed, trying -a 1..."
        ${NVME} fw-commit "/dev/${name}" -s 1 -a 1 >> "${fw_log}" 2>&1
        commit_rc=$?
        if [ ${commit_rc} -ne 0 ]; then
            log_msg "[${name}] ERROR: fw-commit failed, rc=${commit_rc}"
            return 1
        fi
        echo 1 > "/sys/class/nvme/${name%n*}/reset_controller" 2>/dev/null || true
        sleep "${FW_WAIT}"
    else
        sleep 3
    fi

    local t_end
    t_end=$(date '+%Y-%m-%d %H:%M:%S')
    local t_end_epoch
    t_end_epoch=$(date +%s)

    echo "FW Update Start: ${t_start}" >> "${fw_log}"
    echo "FW Update End:   ${t_end}" >> "${fw_log}"
    echo "FW Update Duration (s): $((t_end_epoch - t_start_epoch))" >> "${fw_log}"

    log_msg "[${name}] FW update: ${t_start} -> ${t_end}"
    return 0
}

# Precondition: format + sequential write 2x
precondition_drive() {
    local dev="$1" rd="$2"
    local name
    name=$(basename "$dev")
    local pre_log="${rd}/precondition.log"

    log_msg "[${name}] Precondition: format namespace..."
    ${NVME} format "/dev/${name}" -s 0 -n 1 >> "${pre_log}" 2>&1
    sleep 5

    # Wait for device recovery
    for i in $(seq 1 30); do
        if ls "/dev/${name}" &>/dev/null; then
            break
        fi
        sleep 1
    done

    log_msg "[${name}] Precondition: sequential write pass 1..."
    ${FIO} --name=pre_seq_w1 --filename="/dev/${name}" --rw=write --bs=1024k \
        --numjobs=1 --iodepth=32 --ioengine=libaio --direct=1 \
        --size=100% --time_based --runtime=120 \
        >> "${pre_log}" 2>&1

    log_msg "[${name}] Precondition: sequential write pass 2..."
    ${FIO} --name=pre_seq_w2 --filename="/dev/${name}" --rw=write --bs=1024k \
        --numjobs=1 --iodepth=32 --ioengine=libaio --direct=1 \
        --size=100% --time_based --runtime=120 \
        >> "${pre_log}" 2>&1

    log_msg "[${name}] Precondition completed"
}

# Parse fio iops log and calculate performance drops
# Format: timestamp(ms), value, data_direction, block_size
analyze_fio_perf() {
    local iops_log="$1" result_file="$2"
    local tag="$3"

    if [ ! -f "${iops_log}" ]; then
        echo "No iops log file, skip analysis" > "${result_file}"
        return
    fi

    # Calculate average (skip first 10 points for warmup)
    local total=0 count=0
    local values=()
    while IFS=',' read -r ts val dir bs; do
        if [ ${count} -ge 10 ]; then
            total=$(awk "BEGIN {print ${total} + ${val}}")
            values+=("${val}")
        fi
        count=$((count + 1))
    done < "${iops_log}"

    if [ ${#values[@]} -lt 10 ]; then
        echo "Not enough data points, skip analysis" > "${result_file}"
        return
    fi

    local avg
    avg=$(awk "BEGIN {printf \"%.2f\", ${total} / ${#values[@]}}")
    local threshold
    threshold=$(awk "BEGIN {printf \"%.2f\", ${avg} * 0.5}")

    echo "=== Performance Analysis [${tag}] ===" > "${result_file}"
    echo "Total data points (excl warmup): ${#values[@]}" >> "${result_file}"
    echo "Average IOPS: ${avg}" >> "${result_file}"
    echo "50% threshold: ${threshold}" >> "${result_file}"
    echo "" >> "${result_file}"

    local below_count=0 zero_count=0 max_below_dur=0 cur_below_dur=0 max_zero_dur=0 cur_zero_dur=0

    for val in "${values[@]}"; do
        local is_below
        is_below=$(awk "BEGIN {print (${val} < ${threshold} ? 1 : 0)}")
        local is_zero
        is_zero=$(awk "BEGIN {print (${val} == 0 ? 1 : 0)}")

        if [ "${is_below}" -eq 1 ]; then
            below_count=$((below_count + 1))
            cur_below_dur=$((cur_below_dur + 500))
            [ ${cur_below_dur} -gt ${max_below_dur} ] && max_below_dur=${cur_below_dur}
        else
            cur_below_dur=0
        fi

        if [ "${is_zero}" -eq 1 ]; then
            zero_count=$((zero_count + 1))
            cur_zero_dur=$((cur_zero_dur + 500))
            [ ${cur_zero_dur} -gt ${max_zero_dur} ] && max_zero_dur=${cur_zero_dur}
        else
            cur_zero_dur=0
        fi
    done

    echo "Points below 50% avg: ${below_count} (${below_count} x 500ms = $((below_count * 500 / 1000)).$((below_count * 500 % 1000 / 500))s)" >> "${result_file}"
    echo "Max continuous below 50%: ${max_below_dur}ms ($((max_below_dur / 1000)).$((max_below_dur % 1000 / 500))s)" >> "${result_file}"
    echo "Points with zero IOPS: ${zero_count} (${zero_count} x 500ms = $((zero_count * 500 / 1000)).$((zero_count * 500 % 1000 / 500))s)" >> "${result_file}"
    echo "Max continuous zero: ${max_zero_dur}ms ($((max_zero_dur / 1000)).$((max_zero_dur % 1000 / 500))s)" >> "${result_file}"

    log_msg "Perf analysis [${tag}]: avg=${avg}, below50%=${below_count}pts, zero=${zero_count}pts, max_below_dur=${max_below_dur}ms, max_zero_dur=${max_zero_dur}ms"
}

# ---- per-device test ----

run_device_test() {
    local name="$1"
    local model serial current_fw
    model=$(get_model "${name}")
    serial=$(get_serial "${name}")
    current_fw=$(get_fw_ver "${name}")

    local dev_dir="${RESULT_DIR}/${name}"
    mkdir -p "${dev_dir}"
    local dev_log="${dev_dir}/device_log.txt"

    dev_log_msg() {
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [${name}] $*" | tee -a "${dev_log}"
    }

    dev_log_msg "=== Device Info ==="
    dev_log_msg "Model: ${model}"
    dev_log_msg "Serial: ${serial}"
    dev_log_msg "Current FW: ${current_fw}"

    # Determine FW files based on current version
    local target_fw target_fw_file other_fw other_fw_file
    case "${current_fw}" in
        D3A00003)
            target_fw="D3A00004"
            target_fw_file="${FW_D3A00004}"
            other_fw="D3A00003"
            other_fw_file="${FW_D3A00003}"
            ;;
        D3A00004)
            target_fw="D3A00003"
            target_fw_file="${FW_D3A00003}"
            other_fw="D3A00004"
            other_fw_file="${FW_D3A00004}"
            ;;
        *)
            dev_log_msg "ERROR: Unknown FW version ${current_fw}, skip"
            echo "${name},\"${model}\",${serial},${current_fw},SKIP,unknown_fw" >> "${CSV}"
            return 0
            ;;
    esac

    if [ ! -f "${target_fw_file}" ] || [ ! -f "${other_fw_file}" ]; then
        dev_log_msg "ERROR: FW file not found"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,no_fw_file" >> "${CSV}"
        return 1
    fi

    # Step 2: Record initial smart
    dev_log_msg "Step 2: Recording initial smart..."
    collect_smart "${name}" "${dev_dir}/01_init_smart.txt"

    # Step 3: Query and record FW version
    dev_log_msg "Step 3: Current FW version: ${current_fw}"
    echo "Initial FW: ${current_fw}" > "${dev_dir}/fw_version_history.txt"

    # Clear dmesg
    dmesg -c > /dev/null 2>&1 || true

    # ===== 10 rounds of FW upgrade/downgrade with IO =====
    for round in $(seq 1 ${ROUNDS}); do
        dev_log_msg "========== Round ${round}/${ROUNDS} =========="
        local rd="${dev_dir}/round_${round}"
        mkdir -p "${rd}"

        # Step 4: Precondition
        dev_log_msg "Step 4: Preconditioning drive..."
        precondition_drive "${name}" "${rd}"

        # ===== WRITE TEST with FW UPGRADE =====
        dev_log_msg "Step 5-6: Starting fio random write + FW upgrade..."
        local write_iops_log="${rd}/write_iops.log"
        local write_fio_out="${rd}/write_fio_output.json"

        # Start fio random write in background
        ${FIO} --name=fw_write --filename="/dev/${name}" --rw=randwrite --bs=4k \
            --numjobs=4 --iodepth=32 --ioengine=libaio --direct=1 \
            --time_based --runtime=500 --size=100% \
            --write_iops_log="${rd}/write_iops" --log_avg_msec=500 \
            --output-format=json --output="${write_fio_out}" &
        local fio_write_pid=$!

        # Wait for steady state (~30s)
        sleep 30

        # Check if fio is still running
        if ! kill -0 ${fio_write_pid} 2>/dev/null; then
            dev_log_msg "ERROR: fio write exited early!"
            wait ${fio_write_pid}
            continue
        fi

        # Execute FW upgrade during write IO
        dev_log_msg "Step 6: Upgrading FW during write IO (${current_fw} -> ${target_fw})..."
        if ! fw_update "${name}" "${target_fw_file}" "${rd}"; then
            dev_log_msg "ERROR: FW upgrade during write failed"
            kill ${fio_write_pid} 2>/dev/null || true
            wait ${fio_write_pid} 2>/dev/null || true
            echo "${name},\"${model}\",${serial},${current_fw},FAIL,fw_upgrade_write_fail,round${round}" >> "${CSV}"
            continue
        fi

        # Wait for fio to complete (remaining time)
        dev_log_msg "Waiting for fio write to complete..."
        wait ${fio_write_pid} 2>/dev/null || true
        local fio_write_rc=$?
        dev_log_msg "fio write completed, rc=${fio_write_rc}"

        # Step 7: Check FW version
        local updated_fw
        updated_fw=$(get_fw_ver "${name}")
        dev_log_msg "Step 7: FW after write IO upgrade: ${updated_fw}"
        echo "Round ${round} write-upgrade: ${updated_fw}" >> "${dev_dir}/fw_version_history.txt"

        if [ "${updated_fw}" != "${target_fw}" ]; then
            dev_log_msg "ERROR: FW version mismatch after write upgrade! expected=${target_fw} got=${updated_fw}"
        fi

        # Analyze write performance
        local write_iops_file="${rd}/write_iops_iops.1.log"
        if [ -f "${write_iops_file}" ]; then
            analyze_fio_perf "${write_iops_file}" "${rd}/write_perf_analysis.txt" "write_round${round}"
        fi

        # ===== READ TEST with FW DOWNGRADE =====
        dev_log_msg "Step 8-9: Starting fio random read + FW downgrade..."

        ${FIO} --name=fw_read --filename="/dev/${name}" --rw=randread --bs=4k \
            --numjobs=4 --iodepth=32 --ioengine=libaio --direct=1 \
            --time_based --runtime=500 --size=100% \
            --write_iops_log="${rd}/read_iops" --log_avg_msec=500 \
            --output-format=json --output="${rd}/read_fio_output.json" &
        local fio_read_pid=$!

        # Wait for steady state
        sleep 30

        if ! kill -0 ${fio_read_pid} 2>/dev/null; then
            dev_log_msg "ERROR: fio read exited early!"
            wait ${fio_read_pid}
            continue
        fi

        # Execute FW downgrade during read IO
        dev_log_msg "Step 9: Downgrading FW during read IO (${target_fw} -> ${other_fw})..."
        if ! fw_update "${name}" "${other_fw_file}" "${rd}"; then
            dev_log_msg "ERROR: FW downgrade during read failed"
            kill ${fio_read_pid} 2>/dev/null || true
            wait ${fio_read_pid} 2>/dev/null || true
            echo "${name},\"${model}\",${serial},${current_fw},FAIL,fw_downgrade_read_fail,round${round}" >> "${CSV}"
            continue
        fi

        # Wait for fio to complete
        dev_log_msg "Waiting for fio read to complete..."
        wait ${fio_read_pid} 2>/dev/null || true
        local fio_read_rc=$?
        dev_log_msg "fio read completed, rc=${fio_read_rc}"

        # Step 10: Check FW version
        updated_fw=$(get_fw_ver "${name}")
        dev_log_msg "Step 10: FW after read IO downgrade: ${updated_fw}"
        echo "Round ${round} read-downgrade: ${updated_fw}" >> "${dev_dir}/fw_version_history.txt"

        if [ "${updated_fw}" != "${other_fw}" ]; then
            dev_log_msg "ERROR: FW version mismatch after read downgrade! expected=${other_fw} got=${updated_fw}"
        fi

        # Analyze read performance
        local read_iops_file="${rd}/read_iops_iops.1.log"
        if [ -f "${read_iops_file}" ]; then
            analyze_fio_perf "${read_iops_file}" "${rd}/read_perf_analysis.txt" "read_round${round}"
        fi

        dev_log_msg "Round ${round}/${ROUNDS} completed"
    done

    # ===== Step 12: Collect final smart =====
    dev_log_msg "Step 12: Recording post-test smart..."
    collect_smart "${name}" "${dev_dir}/12_post_smart.txt"
    collect_dmesg "${dev_dir}/12_post_dmesg.txt" "post_fw_io_test"

    # Final FW check
    local final_fw
    final_fw=$(get_fw_ver "${name}")
    dev_log_msg "Final FW version: ${final_fw}"

    echo "${name},\"${model}\",${serial},${current_fw},PASS,completed_${ROUNDS}_rounds" >> "${CSV}"
    dev_log_msg "DEVICE TEST COMPLETED"
}

# ---- main ----

main() {
    if [ -z "${NVME}" ]; then
        echo "ERROR: nvme-cli not found"
        exit 1
    fi
    if [ -z "${FIO}" ]; then
        echo "ERROR: fio not found"
        exit 1
    fi
    if [ "$(id -u)" -ne 0 ]; then
        echo "ERROR: root privileges required"
        exit 1
    fi

    # Verify FW files
    if [ ! -f "${FW_D3A00003}" ]; then
        echo "ERROR: FW file not found: ${FW_D3A00003}"
        exit 1
    fi
    if [ ! -f "${FW_D3A00004}" ]; then
        echo "ERROR: FW file not found: ${FW_D3A00004}"
        exit 1
    fi

    mkdir -p "${RESULT_DIR}"
    > "${LOG}"

    # CSV header with UTF-8 BOM
    printf '\xEF\xBB\xBF' > "${CSV}"
    echo "Device,Model,Serial,OriginalFW,Result,Remark" >> "${CSV}"

    log_msg "BIOS: $(dmidecode -s bios-version 2>/dev/null || echo unknown)"
    log_msg "=== NVMe FW Upgrade/Downgrade Test (With IO) STARTED ==="
    log_msg "Rounds: ${ROUNDS}"
    log_msg "FW files: D3A00003, D3A00004"

    # Select devices: one 6.4T and one 3.2T
    local test_devs=""
    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local n
        n=$(basename "${dev}")
        local m
        m=$(get_model "${n}")
        case "${m}" in
            *216T400*)  # 6.4T model
                [ -z "$(echo "${test_devs}" | grep '6.4T')" ] && test_devs="${test_devs} ${n}:6.4T" ;;
            *213T200*)  # 3.2T model
                [ -z "$(echo "${test_devs}" | grep '3.2T')" ] && test_devs="${test_devs} ${n}:3.2T" ;;
        esac
    done

    if [ -z "${test_devs}" ]; then
        log_msg "WARNING: No typical devices found, using first NVMe device"
        local first_name
        first_name=$(basename "$(ls /dev/nvme*n1 2>/dev/null | head -1)")
        [ -n "${first_name}" ] && test_devs="${first_name}:default"
    fi

    log_msg "Test devices: ${test_devs}"

    local pids=()
    local test_count=0
    for entry in ${test_devs}; do
        local name capacity
        name="${entry%%:*}"
        capacity="${entry##*:}"

        log_msg "--- Device: ${name} (${capacity}) ---"

        if [ "${DRYRUN}" = "--dryrun" ]; then
            local fw_ver
            fw_ver=$(get_fw_ver "${name}")
            log_msg "DRYRUN: Would test ${name} (FW: ${fw_ver}) for ${ROUNDS} rounds with IO"
            echo "${name},$(get_model "${name}"),$(get_serial "${name}"),${fw_ver},DRYRUN,dryrun_${capacity}" >> "${CSV}"
            continue
        fi

        # Run each device test in parallel (background)
        run_device_test "${name}" &
        pids+=($!)
        test_count=$((test_count + 1))
    done

    log_msg "Launched ${test_count} parallel device tests, PIDs: ${pids[*]}"

    # Wait for all background jobs to complete
    local failed=0
    for pid in "${pids[@]}"; do
        wait "${pid}" || failed=$((failed + 1))
    done

    log_msg "=== ALL ${test_count} DEVICE TESTS COMPLETED (${failed} failed) ==="
    echo ""
    echo "Results: ${RESULT_DIR}"
    echo "CSV:      ${CSV}"
    echo "Log:      ${LOG}"
}

main "$@"
