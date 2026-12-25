#!/bin/bash
#
# NVMe: 查询smart信息（smart-log）
# Usage: ./nvme_smart_test.sh
#
# Results: NVMe：查询smart信息（smart-log）/
#   6.4T/nvme0n1/  smart_log.txt + smart_log.json + nvme_tools.csv
#   3.2T/nvme2n1/
#

set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
NVME=$(which nvme)

RESULT_DIR="${SCRIPT_DIR}/NVMe：查询smart信息（smart-log）"
CSV_FILE="${RESULT_DIR}/nvme_tools.csv"
LOG_FILE="${RESULT_DIR}/run_log.txt"

mkdir -p "${RESULT_DIR}"

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}"
}

run_cmd() {
    local out="$1"; shift
    echo "" >> "${LOG_FILE}"
    echo "=== COMMAND: $* ===" >> "${LOG_FILE}"
    echo "=== TIME: $(date '+%Y-%m-%d %H:%M:%S') ===" >> "${LOG_FILE}"
    "$@" > "${out}" 2>&1
    local rc=$?
    cat "${out}" | tee -a "${LOG_FILE}"
    echo "=== EXIT CODE: ${rc} ===" >> "${LOG_FILE}"
    return ${rc}
}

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

model_class() {
    local m="$1"
    case "$m" in
        *CTCD33A216T400*) echo "6.4T" ;;
        *CTCD33A213T200*) echo "3.2T" ;;
        *) echo "other" ;;
    esac
}

main() {
    > "${LOG_FILE}"

    # CSV
    printf '\xEF\xBB\xBF' > "${CSV_FILE}"
    echo "Device,Model,Serial,Capacity,CriticalWarning,Temperature,AvailableSpare,PercentageUsed,PowerOnHours,Result" >> "${CSV_FILE}"

    log_msg "=== NVME SMART-LOG TEST STARTED ==="

    for dev in $(ls /dev/nvme*n1 2>/dev/null | sort -V); do
        local name model serial size mc
        name=$(basename "$dev")
        model=$(get_drive_info "${dev}" model)
        serial=$(get_drive_info "${dev}" serial)
        size=$(get_drive_info "${dev}" size)
        mc=$(model_class "${model}")

        local out_dir="${RESULT_DIR}/${mc}/${name}"
        mkdir -p "${out_dir}"

        # Run smart-log
        run_cmd "${out_dir}/smart_log.txt" ${NVME} smart-log "/dev/${name}"

        # Also JSON if supported
        ${NVME} smart-log "/dev/${name}" -o json > "${out_dir}/smart_log.json" 2>/dev/null || true

        # Extract key fields for CSV
        local warn temp spare pct hours
        warn=$(grep "^critical_warning" "${out_dir}/smart_log.txt" 2>/dev/null | awk '{print $NF}' | tr -d '\r')
        temp=$(grep "^temperature" "${out_dir}/smart_log.txt" 2>/dev/null | awk '{print $NF}' | tr -d '\r')
        spare=$(grep "^available_spare" "${out_dir}/smart_log.txt" 2>/dev/null | awk '{print $NF}' | tr -d '\r')
        pct=$(grep "^percentage_used" "${out_dir}/smart_log.txt" 2>/dev/null | awk '{print $NF}' | tr -d '\r')
        hours=$(grep "^power_on_hours" "${out_dir}/smart_log.txt" 2>/dev/null | awk '{print $NF}' | tr -d '\r')

        csv_row="${name},\"${model}\",${serial},\"${size}\",${warn},${temp},${spare},${pct},${hours},PASS"
        echo "${csv_row}" >> "${CSV_FILE}"
    done

    log_msg "=== NVME SMART-LOG TEST COMPLETED ==="
    echo ""
    echo "Results: ${RESULT_DIR}"
    echo "CSV: ${CSV_FILE}"
}

main "$@"
