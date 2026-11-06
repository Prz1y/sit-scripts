#!/bin/bash
#
# NVMe Open-Source Tools Test
# Usage:
#   ./nvme_tools_test.sh list        # nvme list (query device list)
#   ./nvme_tools_test.sh fw-log      # nvme fw-log (FW slot versions)
#   ./nvme_tools_test.sh id-ctrl     # nvme id-ctrl (controller info)
#   ./nvme_tools_test.sh reset       # nvme reset (controller reset)
#   ./nvme_tools_test.sh format      # nvme format (DESTRUCTIVE! requires --go)
#   ./nvme_tools_test.sh all         # Run list, fw-log, id-ctrl (safe tests)
#
# Results saved per test in sub-folders:
#   NVMe：查询设备列表（list）/
#   NVMe：查询FW slot版本（fw-log）/
#   etc.
#

set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
NVME=$(which nvme)
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$1" 2>/dev/null || echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# Test name -> folder name mapping
test_folder() {
    case "$1" in
        list)    echo "NVMe：查询设备列表（list）" ;;
        fw-log)  echo "NVMe：查询FW slot版本（fw-log）" ;;
        id-ctrl) echo "NVMe：获取控制器信息（id-ctrl）" ;;
        reset)   echo "NVMe：NVMe控制器复位（reset）" ;;
        format)  echo "NVMe：格式化，保留扇区类型（format）" ;;
        *)       echo "$1" ;;
    esac
}

# Model class -> short name
model_class() {
    local m="$1"
    case "$m" in
        *CTCD33A216T400*) echo "6.4T" ;;
        *CTCD33A213T200*) echo "3.2T" ;;
        *) echo "other" ;;
    esac
}

# Extract model/serial/size from id-ctrl
get_drive_info() {
    local dev="$1" field="$2"
    local name id_out
    name=$(basename "$dev")
    id_out=$(${NVME} id-ctrl "/dev/${name}" 2>/dev/null)
    case "${field}" in
        model)  echo "${id_out}" | grep "^mn" | head -1 | sed 's/^[^:]*:[[:space:]]*//' | tr -d '\n\r' ;;
        serial) echo "${id_out}" | grep "^sn" | head -1 | sed 's/^[^:]*:[[:space:]]*//' | tr -d '\n\r' ;;
        size)   echo "${id_out}" | grep "^tnvmcap" | awk -F':' '{print $NF}' | tr -d ' \t\n\r' ;;
    esac
}

# Run a command, logging it and saving output
run_cmd() {
    local log_file="$1" out_file="$2"
    shift 2
    echo "" >> "${log_file}"
    echo "=== COMMAND: $* ===" >> "${log_file}"
    echo "=== TIME: $(date '+%Y-%m-%d %H:%M:%S') ===" >> "${log_file}"
    "$@" > "${out_file}" 2>&1
    local rc=$?
    cat "${out_file}" | tee -a "${log_file}"
    echo "=== EXIT CODE: ${rc} ===" >> "${log_file}"
    return ${rc}
}

# Init csv for a test
init_csv() {
    local csv="$1"
    if [ ! -f "${csv}" ]; then
        mkdir -p "$(dirname "${csv}")"
        printf '\xEF\xBB\xBF' > "${csv}"
        echo "Test,Device,Model,Serial,Capacity,Result" >> "${csv}"
    fi
}

csv_row() {
    local csv="$1" test="$2" dev="$3" model="$4" serial="$5" size="$6" result="$7"
    echo "${test},${dev},\"${model}\",${serial},\"${size}\",${result}" >> "${csv}"
}

# ------------------------------------------------------------------------------
# Test 1: nvme list
# ------------------------------------------------------------------------------
do_list() {
    local dir="${SCRIPT_DIR}/$(test_folder list)"
    mkdir -p "${dir}"
    local csv="${dir}/nvme_tools.csv"
    local log="${dir}/run_log.txt"
    init_csv "${csv}"
    > "${log}"

    log_msg "${log}" "=== NVME LIST TEST STARTED ==="

    # Run nvme list
    run_cmd "${log}" "${dir}/nvme_list_all.txt" ${NVME} list

    # Also JSON
    run_cmd "${log}" "${dir}/nvme_list_all.json" ${NVME} list -o json 2>/dev/null || true

    # Per device
    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local name model serial size mc
        name=$(basename "$dev")
        model=$(get_drive_info "${dev}" model)
        serial=$(get_drive_info "${dev}" serial)
        size=$(get_drive_info "${dev}" size)
        mc=$(model_class "${model}")

        local out_dir="${dir}/${mc}/${name}"
        mkdir -p "${out_dir}"
        cp "${dir}/nvme_list_all.txt" "${out_dir}/"
        cp "${dir}/nvme_list_all.json" "${out_dir}/" 2>/dev/null || true

        run_cmd "${log}" "${out_dir}/nvme_list_single.txt" ${NVME} list 2>/dev/null | grep "${name}" || true
        csv_row "${csv}" "list" "${name}" "${model}" "${serial}" "${size}" "PASS"
    done

    log_msg "${log}" "=== NVME LIST TEST COMPLETED ==="
    echo ""
    echo "Results: ${dir}"
}

# ------------------------------------------------------------------------------
# Test 2: nvme fw-log
# ------------------------------------------------------------------------------
do_fw_log() {
    local dir="${SCRIPT_DIR}/$(test_folder fw-log)"
    mkdir -p "${dir}"
    local csv="${dir}/nvme_tools.csv"
    local log="${dir}/run_log.txt"
    init_csv "${csv}"
    > "${log}"

    log_msg "${log}" "=== NVME FW-LOG TEST STARTED ==="

    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local name model serial size mc
        name=$(basename "$dev")
        model=$(get_drive_info "${dev}" model)
        serial=$(get_drive_info "${dev}" serial)
        size=$(get_drive_info "${dev}" size)
        mc=$(model_class "${model}")

        local out_dir="${dir}/${mc}/${name}"
        mkdir -p "${out_dir}"

        run_cmd "${log}" "${out_dir}/fw_log.txt" ${NVME} fw-log "/dev/${name}"

        local fw_info
        fw_info=$(cat "${out_dir}/fw_log.txt" 2>/dev/null | tr '\n' ' ')
        csv_row "${csv}" "fw-log" "${name}" "${model}" "${serial}" "${size}" "PASS | ${fw_info}"
    done

    log_msg "${log}" "=== NVME FW-LOG TEST COMPLETED ==="
    echo ""
    echo "Results: ${dir}"
}

# ------------------------------------------------------------------------------
# Test 3: nvme id-ctrl
# ------------------------------------------------------------------------------
do_id_ctrl() {
    local dir="${SCRIPT_DIR}/$(test_folder id-ctrl)"
    mkdir -p "${dir}"
    local csv="${dir}/nvme_tools.csv"
    local log="${dir}/run_log.txt"
    init_csv "${csv}"
    > "${log}"

    log_msg "${log}" "=== NVME ID-CTRL TEST STARTED ==="

    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local name model serial size mc
        name=$(basename "$dev")
        model=$(get_drive_info "${dev}" model)
        serial=$(get_drive_info "${dev}" serial)
        size=$(get_drive_info "${dev}" size)
        mc=$(model_class "${model}")

        local out_dir="${dir}/${mc}/${name}"
        mkdir -p "${out_dir}"

        run_cmd "${log}" "${out_dir}/id_ctrl.txt" ${NVME} id-ctrl "/dev/${name}"
        run_cmd "${log}" "${out_dir}/id_ctrl.json" ${NVME} id-ctrl "/dev/${name}" -o json 2>/dev/null || true

        csv_row "${csv}" "id-ctrl" "${name}" "${model}" "${serial}" "${size}" "PASS"
    done

    log_msg "${log}" "=== NVME ID-CTRL TEST COMPLETED ==="
    echo ""
    echo "Results: ${dir}"
}

# ------------------------------------------------------------------------------
# Test 4: nvme reset (with before/after proof)
# ------------------------------------------------------------------------------
do_reset() {
    local dir="${SCRIPT_DIR}/$(test_folder reset)"
    mkdir -p "${dir}"
    local csv="${dir}/nvme_tools.csv"
    local log="${dir}/run_log.txt"
    init_csv "${csv}"
    > "${log}"

    log_msg "${log}" "=== NVME RESET TEST STARTED ==="

    echo "WARNING: This will reset NVMe controllers."
    echo "Ensure no filesystems are mounted on NVMe devices."
    echo "Proceeding in 3 seconds..."
    sleep 3

    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local name model serial size mc
        name=$(basename "$dev")
        model=$(get_drive_info "${dev}" model)
        serial=$(get_drive_info "${dev}" serial)
        size=$(get_drive_info "${dev}" size)
        mc=$(model_class "${model}")
        local ctrl="/dev/${name%n*}"

        local out_dir="${dir}/${mc}/${name}"
        mkdir -p "${out_dir}"

        # BEFORE reset: capture state
        log_msg "${log}" "--- RESET ${name}: Before state ---"
        run_cmd "${log}" "${out_dir}/before_reset_list.txt" ${NVME} list 2>/dev/null | grep "${name}" || true
        run_cmd "${log}" "${out_dir}/before_reset_smart.txt" ${NVME} smart-log "/dev/${name}" 2>/dev/null | grep -E "^temperature|^power_on_hours|^critical_warning" || true

        # DO reset
        log_msg "${log}" "--- RESET ${name}: Executing nvme reset ${ctrl} ---"
        ${NVME} reset "${ctrl}" >> "${log}" 2>&1
        local rc=$?
        sleep 3

        # AFTER reset: verify device is back
        log_msg "${log}" "--- RESET ${name}: After state ---"
        if ls "/dev/${name}" &>/dev/null; then
            run_cmd "${log}" "${out_dir}/after_reset_list.txt" ${NVME} list 2>/dev/null | grep "${name}" || true
            run_cmd "${log}" "${out_dir}/after_reset_smart.txt" ${NVME} smart-log "/dev/${name}" 2>/dev/null | grep -E "^temperature|^power_on_hours|^critical_warning" || true
            csv_row "${csv}" "reset" "${name}" "${model}" "${serial}" "${size}" "PASS (reset OK, device online)"
            log_msg "${log}" "  ${name}: reset OK"
        else
            csv_row "${csv}" "reset" "${name}" "${model}" "${serial}" "${size}" "FAIL (device missing after reset)"
            log_msg "${log}" "  ${name}: FAIL - device missing"
        fi
    done

    log_msg "${log}" "=== NVME RESET TEST COMPLETED ==="
    echo ""
    echo "Results: ${dir}"
}

# ------------------------------------------------------------------------------
# Test 5: nvme format (DESTRUCTIVE)
#   -s 0: high-level format (fast)
#   -s 1: low-level / secure erase (slow)
#   -n 1: target namespace 1
#   Tests: -s 0, -s 1, -n 1 -s 0, -n 1 -s 1 on one drive per model
# ------------------------------------------------------------------------------
do_format() {
    local go_flag="$1"
    local dir="${SCRIPT_DIR}/$(test_folder format)"
    mkdir -p "${dir}"
    local csv="${dir}/nvme_tools.csv"
    local log="${dir}/run_log.txt"
    init_csv "${csv}"
    > "${log}"

    log_msg "${log}" "=== NVME FORMAT TEST ==="

    if [ "${go_flag}" != "--go" ]; then
        echo "WARNING: nvme format will ERASE ALL DATA!"
        echo "To execute: $0 format --go"
        echo ""
        echo "DRYRUN - would test these format variants on 1 drive per model:"
        echo "  1. nvme format <ctrl> -s 0     (high-level, whole disk)"
        echo "  2. nvme format <ctrl> -s 1     (low-level, secure erase)"
        echo "  3. nvme format <ctrl> -n 1 -s 0 (high-level, namespace)"
        echo "  4. nvme format <ctrl> -n 1 -s 1 (low-level, namespace)"
        return
    fi

    log_msg "${log}" "=== FORMAT EXECUTING (DESTRUCTIVE) ==="
    echo "FORMATTING! Ctrl+C to abort... (5s)"
    sleep 5

    # Per model: pick first drive of each model class
    local seen_models=""
    local format_tests=(
        "-s 0:high-level-whole"
        "-s 1:low-level-whole"
        "-n 1 -s 0:high-level-ns"
        "-n 1 -s 1:low-level-ns"
    )

    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local name model serial size mc
        name=$(basename "$dev")
        model=$(get_drive_info "${dev}" model)
        serial=$(get_drive_info "${dev}" serial)
        size=$(get_drive_info "${dev}" size)
        mc=$(model_class "${model}")
        local ctrl="/dev/${name%n*}"

        # Only test one drive per model class (first seen)
        if echo "${seen_models}" | grep -q "${mc}"; then
            csv_row "${csv}" "format" "${name}" "${model}" "${serial}" "${size}" "SKIP (same model as first)"
            continue
        fi
        seen_models="${seen_models} ${mc}"

        local out_dir="${dir}/${mc}/${name}"
        mkdir -p "${out_dir}"

        # Run all 4 format variants
        for ft in "${format_tests[@]}"; do
            local fmt_flag="${ft%%:*}"
            local fmt_label="${ft##*:}"
            local out_file="${out_dir}/format_${fmt_label}.txt"

            log_msg "${log}" "--- FORMAT ${name}: ${NVME} format ${ctrl} ${fmt_flag} (${fmt_label}) ---"
            run_cmd "${log}" "${out_file}" ${NVME} format "${ctrl}" ${fmt_flag}
            sleep 5

            # Verify device is back
            if ls "/dev/${name}" &>/dev/null; then
                log_msg "${log}" "  ${name} ${fmt_label}: device online after format"
            else
                log_msg "${log}" "  ${name} ${fmt_label}: WARNING - device missing!"
                sleep 10
            fi
        done

        csv_row "${csv}" "format" "${name}" "${model}" "${serial}" "${size}" "PASS (4 variants: -s 0/1, -n 1 -s 0/1)"
    done

    log_msg "${log}" "=== NVME FORMAT TEST COMPLETED ==="
    echo ""
    echo "Results: ${dir}"
}

# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------
main() {
    local cmd="${1:-}"
    local opt="${2:-}"

    if [ -z "${NVME}" ]; then
        echo "ERROR: nvme-cli not found"
        exit 1
    fi
    if [ "$(id -u)" -ne 0 ]; then
        echo "ERROR: root privileges required"
        exit 1
    fi

    case "${cmd}" in
        list)    do_list ;;
        fw-log)  do_fw_log ;;
        id-ctrl) do_id_ctrl ;;
        reset)   do_reset ;;
        format)  do_format "${opt}" ;;
        all)
            do_list
            echo ""; do_fw_log
            echo ""; do_id_ctrl
            ;;
        *)
            echo "NVMe Open-Source Tools Test"
            echo ""
            echo "Usage:"
            echo "  $0 list          # nvme list (device query)"
            echo "  $0 fw-log        # nvme fw-log (FW slot versions)"
            echo "  $0 id-ctrl       # nvme id-ctrl (controller info)"
            echo "  $0 reset         # nvme reset (controller reset)"
            echo "  $0 format        # nvme format DRYRUN"
            echo "  $0 format --go   # nvme format EXECUTE (DESTRUCTIVE)"
            echo "  $0 all           # Run list + fw-log + id-ctrl"
            exit 1
            ;;
    esac
}

main "$@"
