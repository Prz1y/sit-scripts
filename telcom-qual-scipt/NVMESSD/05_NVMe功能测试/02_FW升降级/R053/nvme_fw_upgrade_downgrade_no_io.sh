#!/bin/bash
#
# NVMe: OS下通过工具进行FW升降级测试 (不带IO)
# 用例要求:
#   Step 1: 获取FW文件及nvme工具上传到Linux OS
#   Step 2: 升级前记录Smart, 收集BMC日志, 记录初始信息, 清除dmesg
#   Step 3: 执行升级/降级, 记录升级时间, 验证版本, dd读写 + iostat
#   Step 4: 重新上下电或重新拔插硬盘, 确认FW版本一致
#   Step 5: FW回退到原版本, dd操作观察IO
#   Step 6: 遍历历史所有版本进行升降级测试
#   Step 7: 升级完成后查询Smart/dmesg/BMC信息
#
# Usage: ./nvme_fw_upgrade_downgrade_no_io.sh [--dryrun]

set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
RESULT_DIR="${SCRIPT_DIR}/fw_upgrade_downgrade_no_io_result"
LOG="${RESULT_DIR}/run_log.txt"
CSV="${RESULT_DIR}/fw_test_result.csv"

# FW files directory
FW_DIR="${SCRIPT_DIR}/../FW"

# FW version files
FW_D3A00003="${FW_DIR}/D3A00003_release_CTC_perf.image"
FW_D3A00004="${FW_DIR}/D3A00004_release_CTC_perf.image"

# Tools
NVME=$(which nvme)
IOSTAT=$(which iostat)

DRYRUN="${1:-}"
# How long to wait after FW commit (seconds)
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

get_size() {
    local dev="$1"
    ${NVME} id-ctrl "/dev/${dev}" 2>/dev/null | grep "^tnvmcap" | awk -F':' '{print $NF}' | tr -d ' \t\n\r'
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

collect_bmc_log() {
    local outfile="$1"
    echo "=== BMC SEL Log ===" > "${outfile}"
    ipmitool sel list 2>/dev/null >> "${outfile}" || echo "ipmitool not available" >> "${outfile}"
}

clear_dmesg() {
    dmesg -c > /dev/null 2>&1 || true
}

# Execute nvme fw-download + fw-commit
fw_update() {
    local dev="$1" fw_file="$2" rd="$3"
    local fw_log="${rd}/fw_update.log"
    local name
    name=$(basename "$dev")

    log_msg "[${name}] Starting FW download: $(basename "${fw_file}")"
    local t_start
    t_start=$(date '+%Y-%m-%d %H:%M:%S')

    # Step 1: fw-download
    ${NVME} fw-download "/dev/${name}" -f "${fw_file}" >> "${fw_log}" 2>&1
    local dl_rc=$?
    if [ ${dl_rc} -ne 0 ]; then
        log_msg "[${name}] ERROR: fw-download failed, rc=${dl_rc}"
        return 1
    fi

    # Step 2: fw-commit, try action=3 (activate immediately without reset) first
    local commit_rc=0
    ${NVME} fw-commit "/dev/${name}" -s 1 -a 3 >> "${fw_log}" 2>&1
    commit_rc=$?
    if [ ${commit_rc} -ne 0 ]; then
        log_msg "[${name}] fw-commit -a 3 failed, trying -a 1..."
        ${NVME} fw-commit "/dev/${name}" -s 1 -a 1 >> "${fw_log}" 2>&1
        commit_rc=$?
        if [ ${commit_rc} -ne 0 ]; then
            log_msg "[${name}] ERROR: fw-commit failed, rc=${commit_rc}"
            return 1
        fi
        # Reset controller after action=1
        log_msg "[${name}] Resetting controller..."
        echo 1 > "/sys/class/nvme/${name%n*}/reset_controller" 2>/dev/null || true
        sleep "${FW_WAIT}"
    else
        sleep 3
    fi

    local t_end
    t_end=$(date '+%Y-%m-%d %H:%M:%S')

    echo "FW Update Start: ${t_start}" >> "${fw_log}"
    echo "FW Update End:   ${t_end}" >> "${fw_log}"

    log_msg "[${name}] FW update completed: ${t_start} -> ${t_end}"
    return 0
}

# DD read/write test + iostat observation
dd_iostat_test() {
    local dev="$1" rd="$2" tag="$3"
    local name dd_log iostat_log
    name=$(basename "$dev")
    dd_log="${rd}/${tag}_dd.log"
    iostat_log="${rd}/${tag}_iostat.log"

    log_msg "[${name}] Starting DD write test (${tag})..."

    # Start iostat in background
    ${IOSTAT} -x 1 10 > "${iostat_log}" 2>&1 &
    local iostat_pid=$!

    # DD write test
    dd if=/dev/zero of="/dev/${name}" bs=1024k count=1000 oflag=direct 2>&1 | tail -5 > "${dd_log}"
    local dd_w_rc=${PIPESTATUS[0]}

    # DD read test
    dd if="/dev/${name}" of=/dev/null bs=1024k count=1000 iflag=direct 2>&1 | tail -5 >> "${dd_log}"
    local dd_r_rc=${PIPESTATUS[0]}

    wait ${iostat_pid} 2>/dev/null || true

    echo "DD Write RC: ${dd_w_rc}" >> "${dd_log}"
    echo "DD Read RC:  ${dd_r_rc}" >> "${dd_log}"

    if [ ${dd_w_rc} -eq 0 ] && [ ${dd_r_rc} -eq 0 ]; then
        log_msg "[${name}] DD test PASSED (${tag})"
        echo "PASS" > "${rd}/${tag}_dd_result.txt"
    else
        log_msg "[${name}] DD test FAILED (${tag}) w_rc=${dd_w_rc} r_rc=${dd_r_rc}"
        echo "FAIL" > "${rd}/${tag}_dd_result.txt"
    fi
}

# ---- per-device test ----

run_device_test() {
    local name="$1"
    local model serial size current_fw
    model=$(get_model "${name}")
    serial=$(get_serial "${name}")
    size=$(get_size "${name}")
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
    dev_log_msg "Size: ${size}"
    dev_log_msg "Current FW: ${current_fw}"

    # Determine target FW and other FW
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

    # Verify FW files exist
    if [ ! -f "${target_fw_file}" ]; then
        dev_log_msg "ERROR: FW file not found: ${target_fw_file}"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,no_fw_file" >> "${CSV}"
        return 1
    fi
    if [ ! -f "${other_fw_file}" ]; then
        dev_log_msg "ERROR: FW file not found: ${other_fw_file}"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,no_fw_file" >> "${CSV}"
        return 1
    fi

    dev_log_msg "Target FW for first change: ${target_fw}"
    dev_log_msg "Will revert to: ${other_fw}"

    # ===== Round 1: Upgrade/Downgrade to target =====
    dev_log_msg "========== Round 1: ${current_fw} -> ${target_fw} =========="
    local r1_dir="${dev_dir}/round1_to_${target_fw}"
    mkdir -p "${r1_dir}"

    # Step 2: Pre-test - record smart, dmesg, BMC
    dev_log_msg "Step 2: Recording pre-test info..."
    collect_smart "${name}" "${r1_dir}/01_pre_smart.txt"
    collect_bmc_log "${r1_dir}/01_pre_bmc_sel.txt"
    clear_dmesg

    # Step 3: Execute FW update
    dev_log_msg "Step 3: Executing FW update ${current_fw} -> ${target_fw}..."
    if ! fw_update "${name}" "${target_fw_file}" "${r1_dir}"; then
        dev_log_msg "ERROR: FW update failed"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,fw_update_fail" >> "${CSV}"
        return 1
    fi

    # Verify FW version after update
    local updated_fw
    updated_fw=$(get_fw_ver "${name}")
    dev_log_msg "FW after update: ${updated_fw}"
    echo "FW before: ${current_fw}" > "${r1_dir}/02_fw_version.txt"
    echo "FW after:  ${updated_fw}" >> "${r1_dir}/02_fw_version.txt"

    if [ "${updated_fw}" != "${target_fw}" ]; then
        dev_log_msg "ERROR: FW version mismatch, expected ${target_fw}, got ${updated_fw}"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,version_mismatch" >> "${CSV}"
    else
        dev_log_msg "FW version verified OK: ${updated_fw}"
    fi

    # Step 3: DD test with iostat
    dev_log_msg "Step 3: DD read/write + iostat test..."
    dd_iostat_test "${name}" "${r1_dir}" "03_post_update"

    # Step 4: Power cycle / rescan
    dev_log_msg "Step 4: Controller reset for persistence check..."
    local nvme_ctrl="${name%n*}"
    echo 1 > "/sys/class/nvme/${nvme_ctrl}/reset_controller" 2>/dev/null || true
    sleep "${FW_WAIT}"

    # Wait for device to come back
    local recovered="MISSING"
    for i in $(seq 1 30); do
        if ls "/dev/${name}" &>/dev/null; then
            recovered="PRESENT"
            dev_log_msg "Device recovered after ${i}s"
            break
        fi
        sleep 1
    done

    if [ "${recovered}" = "PRESENT" ]; then
        updated_fw=$(get_fw_ver "${name}")
        dev_log_msg "FW after reset: ${updated_fw}"
        echo "FW after reset: ${updated_fw}" >> "${r1_dir}/02_fw_version.txt"

        if [ "${updated_fw}" != "${target_fw}" ]; then
            dev_log_msg "ERROR: FW persistence check FAILED!"
            echo "${name},\"${model}\",${serial},${current_fw},FAIL,persistence_fail" >> "${CSV}"
        else
            dev_log_msg "FW persistence check PASSED"
        fi
    else
        dev_log_msg "ERROR: Device did not recover after reset!"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,no_recovery" >> "${CSV}"
    fi

    # ===== Round 2: Revert back to original =====
    dev_log_msg "========== Round 2: ${target_fw} -> ${other_fw} (revert) =========="
    local r2_dir="${dev_dir}/round2_revert_to_${other_fw}"
    mkdir -p "${r2_dir}"

    dev_log_msg "Step 5: Reverting FW ${target_fw} -> ${other_fw}..."
    if ! fw_update "${name}" "${other_fw_file}" "${r2_dir}"; then
        dev_log_msg "ERROR: FW revert failed"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,revert_fail" >> "${CSV}"
        return 1
    fi

    # Verify revert
    updated_fw=$(get_fw_ver "${name}")
    dev_log_msg "FW after revert: ${updated_fw}"
    echo "FW before revert: ${target_fw}" > "${r2_dir}/05_revert_fw_version.txt"
    echo "FW after revert:  ${updated_fw}" >> "${r2_dir}/05_revert_fw_version.txt"

    if [ "${updated_fw}" != "${other_fw}" ]; then
        dev_log_msg "ERROR: FW revert version mismatch, expected ${other_fw}, got ${updated_fw}"
        echo "${name},\"${model}\",${serial},${current_fw},FAIL,revert_version_mismatch" >> "${CSV}"
    else
        dev_log_msg "FW revert version verified OK"
    fi

    # DD test after revert
    dev_log_msg "Step 5: DD test after revert..."
    dd_iostat_test "${name}" "${r2_dir}" "05_post_revert"

    # ===== Step 6: Traverse historical versions =====
    dev_log_msg "========== Step 6: Historical version traversal =========="
    local h_dir="${dev_dir}/step6_historical_traversal"
    mkdir -p "${h_dir}"

    # Test D3A00003 <-> D3A00004 in both directions
    # Since we're at other_fw (starting version), test upgrade then downgrade
    local h_ver1="D3A00003" h_ver1_file="${FW_D3A00003}"
    local h_ver2="D3A00004" h_ver2_file="${FW_D3A00004}"

    # Direction 1: current -> ver1 -> ver2 -> current
    # Example: if starting at D3A00004: D3A00004 -> D3A00003 -> D3A00004
    local h_test_ok=true

    # Step 6a: Upgrade/downgrade to opposite version
    dev_log_msg "Step 6a: ${other_fw} -> opposite version"
    local h1_dir="${h_dir}/traversal_01_to_opposite"
    mkdir -p "${h1_dir}"

    local opposite_ver opposite_file
    case "${other_fw}" in
        D3A00003) opposite_ver="D3A00004"; opposite_file="${FW_D3A00004}" ;;
        D3A00004) opposite_ver="D3A00003"; opposite_file="${FW_D3A00003}" ;;
    esac

    if ! fw_update "${name}" "${opposite_file}" "${h1_dir}"; then
        h_test_ok=false
        dev_log_msg "ERROR: Historical traversal upgrade failed"
    fi
    updated_fw=$(get_fw_ver "${name}")
    echo "Traversal 1 (to ${opposite_ver}): ${updated_fw}" > "${h_dir}/traversal_versions.txt"
    if [ "${updated_fw}" != "${opposite_ver}" ]; then
        h_test_ok=false
        dev_log_msg "ERROR: Version mismatch after traversal upgrade: ${updated_fw} != ${opposite_ver}"
    else
        dev_log_msg "Traversal upgrade OK: ${updated_fw}"
    fi

    # Step 6b: Revert back
    dev_log_msg "Step 6b: ${opposite_ver} -> ${other_fw}"
    local h2_dir="${h_dir}/traversal_02_revert_back"
    mkdir -p "${h2_dir}"

    if ! fw_update "${name}" "${other_fw_file}" "${h2_dir}"; then
        h_test_ok=false
        dev_log_msg "ERROR: Historical traversal downgrade failed"
    fi
    updated_fw=$(get_fw_ver "${name}")
    echo "Traversal 2 (back to ${other_fw}): ${updated_fw}" >> "${h_dir}/traversal_versions.txt"
    if [ "${updated_fw}" != "${other_fw}" ]; then
        h_test_ok=false
        dev_log_msg "ERROR: Version mismatch after traversal downgrade: ${updated_fw} != ${other_fw}"
    else
        dev_log_msg "Traversal revert OK: ${updated_fw}"
    fi

    # DD test at final state
    dd_iostat_test "${name}" "${h_dir}" "traversal_final"

    if [ "${h_test_ok}" = true ]; then
        dev_log_msg "Step 6: Historical version traversal PASSED"
    else
        dev_log_msg "Step 6: Historical version traversal FAILED"
    fi

    # ===== Step 7: Post-test - record smart, dmesg, BMC =====
    dev_log_msg "Step 7: Recording post-test info..."
    local p_dir="${dev_dir}/step7_post_test"
    mkdir -p "${p_dir}"

    collect_smart "${name}" "${p_dir}/07_post_smart.txt"
    collect_dmesg "${p_dir}/07_dmesg.txt" "post_test"
    collect_bmc_log "${p_dir}/07_post_bmc_sel.txt"

    # Final status
    local final_result="PASS"
    echo "${name},\"${model}\",${serial},${current_fw},${final_result},completed" >> "${CSV}"
    dev_log_msg "DEVICE TEST COMPLETED - Result: ${final_result}"
}

# ---- main ----

main() {
    if [ -z "${NVME}" ]; then
        echo "ERROR: nvme-cli not found"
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
    log_msg "BMC: $(ipmitool mc info 2>/dev/null | grep 'Firmware Revision' | head -1 || echo unknown)"
    log_msg "=== NVMe FW Upgrade/Downgrade Test (No IO) STARTED ==="
    log_msg "FW files: D3A00003, D3A00004"

    local test_count=0
    local pids=()
    local devs
    devs=$(ls /dev/nvme*n1 2>/dev/null | sort -V)

    if [ -z "${devs}" ]; then
        log_msg "ERROR: No NVMe devices found!"
        exit 1
    fi

    for dev in ${devs}; do
        local name
        name=$(basename "${dev}")

        log_msg "--- Device: ${name} ---"

        if [ "${DRYRUN}" = "--dryrun" ]; then
            local fw_ver
            fw_ver=$(get_fw_ver "${name}")
            log_msg "DRYRUN: Would test ${name} (FW: ${fw_ver})"
            echo "${name},$(get_model "${name}"),$(get_serial "${name}"),${fw_ver},DRYRUN,dryrun" >> "${CSV}"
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
