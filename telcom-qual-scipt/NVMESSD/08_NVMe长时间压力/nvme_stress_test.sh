#!/bin/bash
#
# NVMe SSD Long Duration Stress Test
# Usage:
#   ./nvme_stress_test.sh start   <product_name> <nvme_dev1> [nvme_dev2 ...]   # Full test (background)
#   ./nvme_stress_test.sh stop    [nvme_device]                                 # Stop all or specific test
#   ./nvme_stress_test.sh status                                                # Check test status
#   ./nvme_stress_test.sh dryrun  <product_name> <nvme_device>                 # Short dryrun verification
#
# Result folder: nvme_stress_result_<product>/<nvme_device>_<timestamp>/
#

set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
EXPECTED_SPEED="${NVME_EXPECTED_SPEED:-32}"
EXPECTED_WIDTH="${NVME_EXPECTED_WIDTH:-4}"

# Tool paths
FIO=$(which fio)
NVME=$(which nvme)
MPSTAT=$(which mpstat)
GNUPLOT=$(which gnuplot)
IPMITOOL=$(which ipmitool)

log_msg() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}" 2>/dev/null || echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

cleanup_monitors() {
    if [ -n "${TEMP_PID}" ]; then kill "${TEMP_PID}" 2>/dev/null; fi
    if [ -n "${SPEED_PID}" ]; then kill "${SPEED_PID}" 2>/dev/null; fi
    if [ -n "${CPU_PID}" ]; then kill "${CPU_PID}" 2>/dev/null; fi
    if [ -n "${IOSTAT_PID}" ]; then kill "${IOSTAT_PID}" 2>/dev/null; fi
    wait ${TEMP_PID} ${SPEED_PID} ${CPU_PID} ${IOSTAT_PID} 2>/dev/null || true
    TEMP_PID=""; SPEED_PID=""; CPU_PID=""; IOSTAT_PID=""
}

start_monitors() {
    local prefix="$1"
    local test_dir="${RESULT_DIR}/${prefix}"
    mkdir -p "${test_dir}"

    # Temperature monitor every 10s
    (
        while true; do
            ts=$(date '+%Y-%m-%d %H:%M:%S')
            temp=$(${NVME} smart-log "/dev/${DEV_NAME}" 2>/dev/null | grep '^temperature' | sed 's/.*: //' | awk '{print $1}')
            echo "${ts} ${temp}"
            sleep 10
        done
    ) > "${test_dir}/temp.log" 2>&1 &
    TEMP_PID=$!

    # Compare negotiated speed and width with explicit product expectations.
    (
        while true; do
            ts=$(date '+%Y-%m-%d %H:%M:%S')
            speed=$(awk '{print $1}' "/sys/bus/pci/devices/${BUS_ID}/current_link_speed" 2>/dev/null)
            width=$(cat "/sys/bus/pci/devices/${BUS_ID}/current_link_width" 2>/dev/null)
            echo "${ts} BDF=${BUS_ID} speed=${speed}GT/s width=x${width} expected=${EXPECTED_SPEED}GT/s,x${EXPECTED_WIDTH}"
            lspci -s "${BUS_ID}" -vv 2>&1 | sed -n '/LnkCap:/p; /LnkSta:/p'
            if ! awk -v a="${speed}" -v b="${EXPECTED_SPEED}" 'BEGIN {exit !(a != "" && a+0 == b+0)}' || [ "${width}" != "${EXPECTED_WIDTH}" ]; then
                echo "${ts} ERROR: negotiated PCIe speed/width does not match product expectation"
                echo "${ts} speed=${speed} width=${width}" >> "${test_dir}/link_errors.log"
            fi
            sleep 600
        done
    ) > "${test_dir}/speed.log" 2>&1 &
    SPEED_PID=$!

    # CPU monitor every 1s via mpstat
    (
        ${MPSTAT} -P ALL 1 > "${test_dir}/cpu.log" 2>&1
    ) &
    CPU_PID=$!
}

stop_monitors() {
    cleanup_monitors
    sleep 1
}

# Draw BW/IOPS/LAT curves using gnuplot from FIO log files
draw_curves() {
    local test_dir="$1" title="$2"
    (
        cd "${test_dir}" || exit 1
        local gp="curves.gp"
        cat > "${gp}" << 'GP'
set terminal svg enhanced size 1280,768
set datafile separator ","
set grid
set xlabel "Time (sec)"
set xrange [0:*]
set yrange [0:*]
set key outside bottom center
GP
        local tag scale ylabel f direction label comma plot_cmd
        for tag in bw iops lat; do
            scale=1
            case "${tag}" in
                bw) ylabel="Bandwidth (KiB/s)" ;;
                iops) ylabel="IOPS" ;;
                lat) ylabel="Total latency (usec)"; scale=1000 ;;
            esac
            plot_cmd="plot "; comma=""
            for f in *_${tag}.[0-9]*.log; do
                [ -s "${f}" ] || continue
                for direction in 0 1; do
                    awk -F, -v d="${direction}" '$3+0==d {found=1;exit} END {exit !found}' "${f}" || continue
                    label="${f%.log}"
                    if [ "${direction}" = 0 ]; then label="${label} read"; else label="${label} write"; fi
                    plot_cmd="${plot_cmd}${comma}'${f}' using (\$1/1000):(\$3==${direction} ? \$2/${scale} : 1/0) title '${label}' with lines"
                    comma=", "
                done
            done
            if [ -n "${comma}" ]; then
                printf 'set title "%s - %s"\nset ylabel "%s"\nset output "%s_%s.svg"\n%s\n' \
                    "${title}" "${tag}" "${ylabel}" "${title}" "${tag}" "${plot_cmd}" >> "${gp}"
            fi
        done
        if [ -s temp.log ]; then
            python3 - << 'PY'
from datetime import datetime
rows = []
for line in open('temp.log'):
    parts = line.split()
    if len(parts) < 3:
        continue
    try:
        stamp = datetime.strptime(' '.join(parts[:2]), '%Y-%m-%d %H:%M:%S')
        temperature = float(parts[-1])
        rows.append((stamp, temperature))
    except ValueError:
        continue
with open('temp_formatted.csv', 'w') as output:
    for stamp, temperature in rows:
        output.write('%s,%s\n' % ((stamp - rows[0][0]).total_seconds(), temperature))
PY
            if [ -s temp_formatted.csv ]; then
                printf 'set title "%s - Temperature"\nset ylabel "Temperature (C)"\nset output "%s_temperature.svg"\nplot "temp_formatted.csv" using 1:2 title "Temperature" with lines\n' \
                    "${title}" "${title}" >> "${gp}"
            fi
        fi
        "${GNUPLOT}" "${gp}" > plot_stdout.log 2> plot_stderr.log || exit 1
        python3 "${SCRIPT_DIR}/summarize_latency.py" fio_output.log latency_summary.csv || exit 1
    )
    local rc=$?
    if [ "${rc}" -ne 0 ]; then
        log_msg "ERROR: curve/latency generation failed for ${title}"
        echo "COLLECTION_FAILED ${title}" >> "${STATE_FILE}"
    fi
    return "${rc}"
}

check_step_logs() {
    local test_dir="$1"
    local step_label="$2"

    log_msg "Checking OS/BMC logs after ${step_label}..."

    dmesg -T > "${test_dir}/dmesg_full.log" 2>&1
    dmesg -T 2>/dev/null | grep -iE "error|fail|bug|warn|nvme|pcie|hung|reset|timeout|corrupt|bad|critical|segfault|oops|panic|call trace|ata[0-9]" > "${test_dir}/dmesg_check.log" 2>&1 || true
    local dmesg_count
    dmesg_count=$(wc -l < "${test_dir}/dmesg_check.log" 2>/dev/null || echo 0)

    if [ -n "${IPMITOOL}" ]; then
        ${IPMITOOL} sel elist > "${test_dir}/sel_full.log" 2>&1 || return 1
        tail -30 "${test_dir}/sel_full.log" > "${test_dir}/sel_check.log"
    fi

    if [ "${dmesg_count}" -gt 0 ] 2>/dev/null; then
        log_msg "WARNING: ${dmesg_count} dmesg error/warning lines found after ${step_label} (see ${test_dir}/dmesg_check.log)"
    else
        log_msg "No dmesg errors/warnings found after ${step_label}"
    fi
    if [ -s "${test_dir}/link_errors.log" ]; then
        log_msg "ERROR: PCIe negotiation mismatch recorded in ${test_dir}/link_errors.log"
        return 1
    fi
    return 0
}

get_dev_info() {
    local label="$1"
    local outfile="${RESULT_DIR}/${label}.log"

    {
        echo "========== Device Info: ${DEV_NAME} [${label}] =========="
        echo "Time: $(date '+%Y-%m-%d %H:%M:%S')"
        echo ""
        echo "--- NVMe List ---"
        ${NVME} list | grep -E "Node|${DEV_NAME}"
        echo ""
        echo "--- NVMe SMART ---"
        ${NVME} smart-log "/dev/${DEV_NAME}" 2>/dev/null
        echo ""
        echo "--- NVMe ID Ctrl ---"
        ${NVME} id-ctrl "/dev/${DEV_NAME}" 2>/dev/null | head -30
        echo ""
        echo "--- PCIe Link Speed ---"
        lspci -s "${BUS_ID}" -vvv 2>/dev/null | grep Speed
        echo ""
        echo "--- Disk Usage ---"
        lsblk "/dev/${DEV_NAME}" 2>/dev/null
    } > "${outfile}" 2>&1
}

# Precondition: sequential write
do_seq_precondition() {
    log_msg "Starting sequential write precondition (128k, 2 passes)..."
    local dir="${RESULT_DIR}/01_seq_precondition"
    mkdir -p "${dir}"

    local size_arg="--size=100%"
    if [ "${DRYRUN}" = "true" ]; then
        size_arg="--size=${NVME_DRYRUN_SEQ_SIZE:-${NVME_DRYRUN_SIZE:-10G}}"
        log_msg "DRYRUN: precondition ${size_arg}"
    fi

    start_monitors "01_seq_precondition"

    ${FIO} --rw=write --bs=128k --numjobs=1 --iodepth=128 --ioengine=libaio \
        --loop=2 --name=seq_precondition --filename="/dev/${DEV_NAME}" ${size_arg} \
        --direct=1 --group_reporting \
        --write_bw_log="${dir}/seq_precondition_bw" \
        --write_iops_log="${dir}/seq_precondition_iops" \
        --write_lat_log="${dir}/seq_precondition_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "SEQ PRECONDITION FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "Sequential write precondition completed OK"

    draw_curves "${dir}" "01_seq_precondition" || return 1
    get_dev_info "01_after_seq_precondition"
    echo "01_seq_precondition_DONE" >> "${STATE_FILE}"
    return 0
}

# Sequential read stress: 2h
do_seq_read_stress() {
    log_msg "Starting sequential read stress (128k, numjobs=1, iodepth=128, 2h)..."
    local dir="${RESULT_DIR}/02_seq_read_stress"
    mkdir -p "${dir}"

    local runtime_sec=$((2 * 3600))
    if [ "${DRYRUN}" = "true" ]; then
        runtime_sec=${NVME_DRYRUN_RUNTIME:-60}
        log_msg "DRYRUN: runtime reduced to ${runtime_sec}s"
    fi

    start_monitors "02_seq_read_stress"

    ${FIO} --rw=read --bs=128k --numjobs=1 --iodepth=128 --ioengine=libaio \
        -thread --time_based --ramp_time=${RAMP_TIME:-60} --norandommap \
        --runtime=${runtime_sec} \
        --name=seq_read_stress --filename="/dev/${DEV_NAME}" --size=100% \
        --direct=1 --group_reporting \
        --write_bw_log="${dir}/seq_read_bw" \
        --write_iops_log="${dir}/seq_read_iops" \
        --write_lat_log="${dir}/seq_read_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "SEQ READ STRESS FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "Sequential read stress completed OK"

    draw_curves "${dir}" "02_seq_read" || return 1
    get_dev_info "02_after_seq_read"
    echo "02_seq_read_DONE" >> "${STATE_FILE}"
    return 0
}

# Sequential write stress: 10h
do_seq_write_stress() {
    log_msg "Starting sequential write stress (128k, numjobs=1, iodepth=128, 10h)..."
    local dir="${RESULT_DIR}/03_seq_write_stress"
    mkdir -p "${dir}"

    local runtime_sec=$((10 * 3600))
    if [ "${DRYRUN}" = "true" ]; then
        runtime_sec=${NVME_DRYRUN_RUNTIME:-60}
        log_msg "DRYRUN: runtime reduced to ${runtime_sec}s"
    fi

    start_monitors "03_seq_write_stress"

    ${FIO} --rw=write --bs=128k --numjobs=1 --iodepth=128 --ioengine=libaio \
        -thread --time_based --ramp_time=${RAMP_TIME:-60} --norandommap \
        --runtime=${runtime_sec} \
        --name=seq_write_stress --filename="/dev/${DEV_NAME}" --size=100% \
        --direct=1 --group_reporting \
        --write_bw_log="${dir}/seq_write_bw" \
        --write_iops_log="${dir}/seq_write_iops" \
        --write_lat_log="${dir}/seq_write_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "SEQ WRITE STRESS FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "Sequential write stress completed OK"

    draw_curves "${dir}" "03_seq_write" || return 1
    get_dev_info "03_after_seq_write"
    echo "03_seq_write_DONE" >> "${STATE_FILE}"
    return 0
}

# Precondition: 4K random write (2 passes)
do_rand_precondition() {
    log_msg "Starting 4K random write precondition (numjobs=4, iodepth=128, 2 passes)..."
    local dir="${RESULT_DIR}/04_rand_precondition"
    mkdir -p "${dir}"

    local size_arg="--size=100%"
    if [ "${DRYRUN}" = "true" ]; then
        size_arg="--size=${NVME_DRYRUN_RAND_SIZE:-${NVME_DRYRUN_SIZE:-10G}}"
        log_msg "DRYRUN: precondition ${size_arg}"
    fi

    start_monitors "04_rand_precondition"

    ${FIO} --rw=randwrite --bs=4k --numjobs=4 --iodepth=128 --ioengine=libaio \
        --loop=2 --name=rand_precondition --filename="/dev/${DEV_NAME}" ${size_arg} \
        --direct=1 --group_reporting --norandommap \
        --write_bw_log="${dir}/rand_precondition_bw" \
        --write_iops_log="${dir}/rand_precondition_iops" \
        --write_lat_log="${dir}/rand_precondition_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "RAND PRECONDITION FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "4K random write precondition completed OK"

    draw_curves "${dir}" "04_rand_precondition" || return 1
    get_dev_info "04_after_rand_precondition"
    echo "04_rand_precondition_DONE" >> "${STATE_FILE}"
    return 0
}

# Random read stress: 2h
do_rand_read_stress() {
    log_msg "Starting random read stress (4k, numjobs=8, iodepth=128, 2h)..."
    local dir="${RESULT_DIR}/05_rand_read_stress"
    mkdir -p "${dir}"

    local runtime_sec=$((2 * 3600))
    if [ "${DRYRUN}" = "true" ]; then
        runtime_sec=${NVME_DRYRUN_RUNTIME:-60}
        log_msg "DRYRUN: runtime reduced to ${runtime_sec}s"
    fi

    start_monitors "05_rand_read_stress"

    ${FIO} --rw=randread --bs=4k --numjobs=8 --iodepth=128 --ioengine=libaio \
        -thread --time_based --ramp_time=${RAMP_TIME:-60} --norandommap \
        --runtime=${runtime_sec} \
        --name=rand_read_stress --filename="/dev/${DEV_NAME}" --size=100% \
        --direct=1 --group_reporting \
        --write_bw_log="${dir}/rand_read_bw" \
        --write_iops_log="${dir}/rand_read_iops" \
        --write_lat_log="${dir}/rand_read_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "RAND READ STRESS FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "Random read stress completed OK"

    draw_curves "${dir}" "05_rand_read" || return 1
    get_dev_info "05_after_rand_read"
    echo "05_rand_read_DONE" >> "${STATE_FILE}"
    return 0
}

# Random write stress: 10h
do_rand_write_stress() {
    log_msg "Starting random write stress (4k, numjobs=8, iodepth=128, 10h)..."
    local dir="${RESULT_DIR}/06_rand_write_stress"
    mkdir -p "${dir}"

    local runtime_sec=$((10 * 3600))
    if [ "${DRYRUN}" = "true" ]; then
        runtime_sec=${NVME_DRYRUN_RUNTIME:-60}
        log_msg "DRYRUN: runtime reduced to ${runtime_sec}s"
    fi

    start_monitors "06_rand_write_stress"

    ${FIO} --rw=randwrite --bs=4k --numjobs=8 --iodepth=128 --ioengine=libaio \
        -thread --time_based --ramp_time=${RAMP_TIME:-60} --norandommap \
        --runtime=${runtime_sec} \
        --name=rand_write_stress --filename="/dev/${DEV_NAME}" --size=100% \
        --direct=1 --group_reporting \
        --write_bw_log="${dir}/rand_write_bw" \
        --write_iops_log="${dir}/rand_write_iops" \
        --write_lat_log="${dir}/rand_write_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "RAND WRITE STRESS FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "Random write stress completed OK"

    draw_curves "${dir}" "06_rand_write" || return 1
    get_dev_info "06_after_rand_write"
    echo "06_rand_write_DONE" >> "${STATE_FILE}"
    return 0
}

# Random RW 70/30 stress: 2h
do_randrw_stress() {
    log_msg "Starting random RW 70/30 stress (4k, numjobs=8, iodepth=128, 2h)..."
    local dir="${RESULT_DIR}/07_randrw_stress"
    mkdir -p "${dir}"

    local runtime_sec=$((2 * 3600))
    if [ "${DRYRUN}" = "true" ]; then
        runtime_sec=${NVME_DRYRUN_RUNTIME:-60}
        log_msg "DRYRUN: runtime reduced to ${runtime_sec}s"
    fi

    start_monitors "07_randrw_stress"

    ${FIO} --rw=randrw --rwmixread=70 --bs=4k --numjobs=8 --iodepth=128 --ioengine=libaio \
        -thread --time_based --ramp_time=${RAMP_TIME:-60} --norandommap \
        --runtime=${runtime_sec} \
        --name=randrw_stress --filename="/dev/${DEV_NAME}" --size=100% \
        --direct=1 --group_reporting \
        --write_bw_log="${dir}/randrw_bw" \
        --write_iops_log="${dir}/randrw_iops" \
        --write_lat_log="${dir}/randrw_lat" \
        --log_avg_msec=1000 --output-format=json \
        2>&1 | tee "${dir}/fio_output.log"
    local rc=$?

    stop_monitors

    if [ ${rc} -ne 0 ]; then
        log_msg "RANDRW STRESS FAILED (rc=${rc})"
        echo "FAILED" >> "${STATE_FILE}"
        return ${rc}
    fi
    log_msg "Random RW 70/30 stress completed OK"

    draw_curves "${dir}" "07_randrw" || return 1
    get_dev_info "07_after_randrw"
    echo "07_randrw_DONE" >> "${STATE_FILE}"
    return 0
}

# Collect final OS / BMC logs
collect_final_logs() {
    log_msg "Collecting final OS / BMC logs..."

    if [ -f /var/log/messages ]; then
        cp /var/log/messages "${RESULT_DIR}/99_messages.log" 2>/dev/null || true
    elif [ -f /var/log/syslog ]; then
        cp /var/log/syslog "${RESULT_DIR}/99_messages.log" 2>/dev/null || true
    elif command -v journalctl >/dev/null 2>&1; then
        journalctl --no-pager > "${RESULT_DIR}/99_messages.log" 2>/dev/null || true
    fi
    dmesg -T > "${RESULT_DIR}/99_dmesg.log" 2>&1 || dmesg > "${RESULT_DIR}/99_dmesg.log" 2>&1 || true
    ${IPMITOOL} sel elist > "${RESULT_DIR}/99_sel.log" 2>&1 || true
    ${IPMITOOL} sel elist 2>/dev/null | head -50 > "${RESULT_DIR}/99_sel_brief.log" 2>&1 || true

    dmesg -T 2>/dev/null | grep -iE "error|fail|bug|warn|nvme|pcie|hung|reset|timeout|corrupt|bad|critical" > "${RESULT_DIR}/99_dmesg_errors.log" 2>&1 || true

    log_msg "Final logs collected"
}

# --- Main test flow ---
run_full_test() {
    log_msg "============================================"
    log_msg "NVMe SSD Stress Test STARTED"
    log_msg "Device: /dev/${DEV_NAME}"
    log_msg "Result Dir: ${RESULT_DIR}"
    log_msg "============================================"

    local overall_rc=0

    # Step 2-3: Clear logs, collect initial info, security erase
    log_msg "Clearing dmesg..."
    if [ "${NVME_DMESG_PRECLEARED:-0}" != 1 ]; then dmesg -C 2>/dev/null || true; fi

    log_msg "Collecting initial device info..."
    get_dev_info "00_initial_info"

    if [ "${DRYRUN}" != "true" ]; then
        log_msg "Performing security erase..."
        ${NVME} format "/dev/${DEV_NAME}" -s 1 2>&1 | tee -a "${LOG_FILE}"
        local erase_rc=$?
        echo "${erase_rc}" > "${RESULT_DIR}/00_security_erase_exit.txt"
        if [ "${erase_rc}" -ne 0 ]; then
            log_msg "ERROR: security erase failed (rc=${erase_rc}); no workload will be started"
            echo "SECURITY_ERASE_FAILED rc=${erase_rc}" >> "${STATE_FILE}"
            collect_final_logs
            rm -f "${SCRIPT_DIR}/.nvme_stress_test_${DEV_NAME}.pid"
            exit "${erase_rc}"
        fi
        sleep 10
        get_dev_info "00_after_erase"
    else
        log_msg "DRYRUN: skipping security erase"
    fi

    # Step 4: Sequential write precondition
    do_seq_precondition || overall_rc=1
    check_step_logs "${RESULT_DIR}/01_seq_precondition" "01_seq_precondition" || overall_rc=1
    sleep "${NVME_STEP_PAUSE:-30}"

    # Step 5: Sequential read 2h
    if [ ${overall_rc} -eq 0 ]; then
        do_seq_read_stress || overall_rc=1
        check_step_logs "${RESULT_DIR}/02_seq_read_stress" "02_seq_read_stress" || overall_rc=1
        sleep "${NVME_STEP_PAUSE:-30}"
    fi

    # Step 6: Sequential write 10h
    if [ ${overall_rc} -eq 0 ]; then
        do_seq_write_stress || overall_rc=1
        check_step_logs "${RESULT_DIR}/03_seq_write_stress" "03_seq_write_stress" || overall_rc=1
        sleep "${NVME_STEP_PAUSE:-30}"
    fi

    # Step 7: 4K random write precondition
    if [ ${overall_rc} -eq 0 ]; then
        do_rand_precondition || overall_rc=1
        check_step_logs "${RESULT_DIR}/04_rand_precondition" "04_rand_precondition" || overall_rc=1
        sleep "${NVME_STEP_PAUSE:-30}"
    fi

    # Step 8: Random read 2h
    if [ ${overall_rc} -eq 0 ]; then
        do_rand_read_stress || overall_rc=1
        check_step_logs "${RESULT_DIR}/05_rand_read_stress" "05_rand_read_stress" || overall_rc=1
        sleep "${NVME_STEP_PAUSE:-30}"
    fi

    # Step 9: Random write 10h
    if [ ${overall_rc} -eq 0 ]; then
        do_rand_write_stress || overall_rc=1
        check_step_logs "${RESULT_DIR}/06_rand_write_stress" "06_rand_write_stress" || overall_rc=1
        sleep "${NVME_STEP_PAUSE:-30}"
    fi

    # Step 10: Random RW 70/30 2h
    if [ ${overall_rc} -eq 0 ]; then
        do_randrw_stress || overall_rc=1
        check_step_logs "${RESULT_DIR}/07_randrw_stress" "07_randrw_stress" || overall_rc=1
    fi

    # Final: Collect OS/BMC logs
    collect_final_logs

    get_dev_info "99_final_info"

    if [ ${overall_rc} -eq 0 ]; then
        log_msg "============================================"
        log_msg "ALL TESTS COMPLETED SUCCESSFULLY"
        log_msg "Results saved in: ${RESULT_DIR}"
        log_msg "============================================"
        echo "ALL_DONE" >> "${STATE_FILE}"
    else
        log_msg "============================================"
        log_msg "TEST COMPLETED WITH ERRORS (check logs)"
        log_msg "Results saved in: ${RESULT_DIR}"
        log_msg "============================================"
        echo "COMPLETED_WITH_ERRORS" >> "${STATE_FILE}"
    fi

    rm -f "${SCRIPT_DIR}/.nvme_stress_test_${DEV_NAME}.pid"
    exit ${overall_rc}
}

# --- Command: start ---
cmd_start() {
    local PRODUCT_NAME="$1"
    shift
    local DEV_NAMES=("$@")

    if [ ${#DEV_NAMES[@]} -eq 0 ]; then
        echo "ERROR: at least one NVMe device required"
        echo "Usage: $0 start <product_name> <nvme_device1> [nvme_device2 ...]"
        exit 1
    fi

    if [ -z "${FIO}" ]; then
        echo "ERROR: fio not found. Please install fio first."
        exit 1
    fi
    if [ -z "${NVME}" ]; then
        echo "ERROR: nvme-cli not found. Please install nvme-cli first."
        exit 1
    fi

    local tool
    for tool in fio nvme mpstat gnuplot ipmitool lspci python3; do
        command -v "${tool}" >/dev/null || { echo "ERROR: missing ${tool}"; exit 1; }
    done
    local launched=0
    for DEV_NAME in "${DEV_NAMES[@]}"; do
        local PID_FILE="${SCRIPT_DIR}/.nvme_stress_test_${DEV_NAME}.pid"
        if [ -f "${PID_FILE}" ]; then
            local old_pid
            old_pid=$(cat "${PID_FILE}")
            if kill -0 "${old_pid}" 2>/dev/null; then
                echo "WARNING: Test already running for /dev/${DEV_NAME} (PID: ${old_pid}), skipping"
                continue
            fi
        fi

        if [ ! -b "/dev/${DEV_NAME}" ]; then
            echo "ERROR: /dev/${DEV_NAME} is not a valid block device, skipping"
            continue
        fi

        local BUS_ID
        BUS_ID=$(basename "$(readlink -f "/sys/class/nvme/${DEV_NAME%n*}/device")")
        local TIMESTAMP
        TIMESTAMP=$(date +%Y%m%d_%H%M%S)
        local RESULT_DIR="${SCRIPT_DIR}/nvme_stress_result_${PRODUCT_NAME}/${DEV_NAME}_${TIMESTAMP}"
        local LOG_FILE="${RESULT_DIR}/main.log"
        local STATE_FILE="${SCRIPT_DIR}/.nvme_stress_test_${DEV_NAME}.state"

        mkdir -p "${RESULT_DIR}"
        rm -f "${STATE_FILE}"

        echo "Starting NVMe stress test on /dev/${DEV_NAME}..."
        echo "  Product: ${PRODUCT_NAME}"
        echo "  Result directory: ${RESULT_DIR}"

        nohup bash "$0" _internal_run "${DEV_NAME}" "${BUS_ID}" "${RESULT_DIR}" "${LOG_FILE}" "${STATE_FILE}" "false" > /dev/null 2>&1 &
        local pid=$!
        echo "${pid}" > "${PID_FILE}"
        echo "  Test started (PID: ${pid})"
        echo "  Monitor: tail -f ${LOG_FILE}"
        echo ""
        launched=$((launched + 1))
    done

    if [ ${launched} -gt 0 ]; then
        echo "${launched} test(s) started. Check status: $0 status"
    else
        echo "No tests were started."
    fi
}

# --- Command: stop ---
cmd_stop() {
    local target_dev="$1"
    local pid_files

    if [ -n "${target_dev}" ]; then
        pid_files=("${SCRIPT_DIR}/.nvme_stress_test_${target_dev}.pid")
    else
        pid_files=($(ls "${SCRIPT_DIR}"/.nvme_stress_test_*.pid 2>/dev/null))
    fi

    if [ ${#pid_files[@]} -eq 0 ] || [ ! -f "${pid_files[0]}" ]; then
        echo "No test is running (no PID files found)"
        exit 0
    fi

    for pf in "${pid_files[@]}"; do
        if [ ! -f "${pf}" ]; then
            continue
        fi

        local pid
        pid=$(cat "${pf}")
        local dev_name
        dev_name=$(basename "${pf}" | sed 's/^\.nvme_stress_test_//' | sed 's/\.pid$//')
        local state_file="${SCRIPT_DIR}/.nvme_stress_test_${dev_name}.state"

        if ! kill -0 "${pid}" 2>/dev/null; then
            echo "Test for /dev/${dev_name} is not running (PID ${pid} not found)"
            rm -f "${pf}"
            continue
        fi

        echo "Stopping test for /dev/${dev_name} (PID: ${pid})..."
        kill "${pid}" 2>/dev/null
        sleep 2

        if kill -0 "${pid}" 2>/dev/null; then
            echo "Force killing..."
            kill -9 "${pid}" 2>/dev/null
        fi

        pkill -f "filename=/dev/${dev_name}" 2>/dev/null || true

        rm -f "${pf}"
        echo "STOPPED_BY_USER" >> "${state_file}" 2>/dev/null || true
        echo "Test for /dev/${dev_name} stopped"
    done

    local remaining
    remaining=$(ls "${SCRIPT_DIR}"/.nvme_stress_test_*.pid 2>/dev/null | wc -l)
    if [ "${remaining}" -eq 0 ]; then
        pkill -f "mpstat" 2>/dev/null || true
    fi
}

# --- Command: status ---
cmd_status() {
    local pid_files
    pid_files=($(ls "${SCRIPT_DIR}"/.nvme_stress_test_*.pid 2>/dev/null))

    if [ ${#pid_files[@]} -eq 0 ] || [ ! -f "${pid_files[0]}" ]; then
        echo "No test is running"
        exit 0
    fi

    for pf in "${pid_files[@]}"; do
        if [ ! -f "${pf}" ]; then
            continue
        fi

        local pid
        pid=$(cat "${pf}")
        local dev_name
        dev_name=$(basename "${pf}" | sed 's/^\.nvme_stress_test_//' | sed 's/\.pid$//')
        local state_file="${SCRIPT_DIR}/.nvme_stress_test_${dev_name}.state"

        echo "--- /dev/${dev_name} ---"
        if kill -0 "${pid}" 2>/dev/null; then
            echo "  Status: RUNNING (PID: ${pid})"
            if [ -f "${state_file}" ]; then
                echo "  Progress:"
                while IFS= read -r line; do
                    echo "    ${line}"
                done < "${state_file}"
            fi
        else
            echo "  Status: STOPPED (PID ${pid} not alive)"
            if [ -f "${state_file}" ]; then
                echo "  Last known state:"
                while IFS= read -r line; do
                    echo "    ${line}"
                done < "${state_file}"
            fi
        fi
        echo ""
    done
}

# --- Command: dryrun ---
cmd_dryrun() {
    local PRODUCT_NAME="$1"
    local DEV_NAME="$2"

    if [ -z "${PRODUCT_NAME}" ] || [ -z "${DEV_NAME}" ]; then
        echo "Usage: $0 dryrun <product_name> <nvme_device>"
        echo "Example: $0 dryrun MySSD nvme1n1"
        exit 1
    fi

    local PID_FILE="${SCRIPT_DIR}/.nvme_stress_test_${DEV_NAME}.pid"
    if [ -f "${PID_FILE}" ]; then
        local old_pid
        old_pid=$(cat "${PID_FILE}")
        if kill -0 "${old_pid}" 2>/dev/null; then
            echo "ERROR: Test is already running for /dev/${DEV_NAME} (PID: ${old_pid})"
            exit 1
        fi
    fi

    if [ -z "${FIO}" ]; then
        echo "ERROR: fio not found"
        exit 1
    fi
    if [ -z "${NVME}" ]; then
        echo "ERROR: nvme-cli not found"
        exit 1
    fi

    if [ ! -b "/dev/${DEV_NAME}" ]; then
        echo "ERROR: /dev/${DEV_NAME} is not a valid block device"
        exit 1
    fi

    local BUS_ID
    BUS_ID=$(basename "$(readlink -f "/sys/class/nvme/${DEV_NAME%n*}/device")")
    local TIMESTAMP
    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    local RESULT_DIR="${SCRIPT_DIR}/nvme_stress_result_${PRODUCT_NAME}/${DEV_NAME}_dryrun_${TIMESTAMP}"
    local LOG_FILE="${RESULT_DIR}/main.log"
    local STATE_FILE="${SCRIPT_DIR}/.nvme_stress_test_${DEV_NAME}.state"

    mkdir -p "${RESULT_DIR}"
    rm -f "${STATE_FILE}"

    echo "===="
    echo "DRYRUN MODE - Short verification test"
    echo "Product: ${PRODUCT_NAME}"
    echo "Device: /dev/${DEV_NAME}"
    echo "Result directory: ${RESULT_DIR}"
    echo "===="
    echo ""
    echo "All stress tests will run for ${NVME_DRYRUN_RUNTIME:-60} seconds instead of hours."
    echo "Security erase will be SKIPPED."
    echo ""

    bash "$0" _internal_run "${DEV_NAME}" "${BUS_ID}" "${RESULT_DIR}" "${LOG_FILE}" "${STATE_FILE}" "true"
    local rc=$?

    echo ""
    echo "===="
    echo "DRYRUN COMPLETED (exit code: ${rc})"
    echo "Results saved in: ${RESULT_DIR}"
    echo "===="
}

# --- Internal entry point (called from start or dryrun) ---
if [ "$1" = "_internal_run" ]; then
    DEV_NAME="$2"
    BUS_ID="$3"
    RESULT_DIR="$4"
    LOG_FILE="$5"
    STATE_FILE="$6"
    DRYRUN="$7"
    if [ "${DRYRUN}" = true ]; then RAMP_TIME=${NVME_DRYRUN_RAMP:-60}; fi
    log_msg "Internal run started (DRYRUN=${DRYRUN})"
    run_full_test
    exit $?
fi

# --- CLI Dispatch ---
CMD="$1"
shift 2>/dev/null || true

case "${CMD}" in
    start)
        if [ $# -lt 2 ]; then
            echo "Usage: $0 start <product_name> <nvme_device1> [nvme_device2 ...]"
            echo "Example: $0 start MySSD nvme0n1 nvme1n1"
            exit 1
        fi
        cmd_start "$@"
        ;;
    stop)
        cmd_stop "$@"
        ;;
    status)
        cmd_status
        ;;
    dryrun)
        if [ $# -lt 2 ]; then
            echo "Usage: $0 dryrun <product_name> <nvme_device>"
            echo "Example: $0 dryrun MySSD nvme1n1"
            exit 1
        fi
        cmd_dryrun "$@"
        ;;
    *)
        echo "NVMe SSD Long Duration Stress Test"
        echo ""
        echo "Usage:"
        echo "  $0 start   <product_name> <nvme_device1> [nvme_device2 ...]   # Start full test in background"
        echo "  $0 stop    [nvme_device]                                       # Stop all tests or specific device"
        echo "  $0 status                                                      # Check test status"
        echo "  $0 dryrun  <product_name> <nvme_device>                       # Short dryrun verification (foreground)"
        echo ""
        echo "Examples:"
        echo "  $0 start MySSD nvme0n1"
        echo "  $0 start MySSD nvme0n1 nvme1n1 nvme2n1"
        echo "  $0 dryrun MySSD nvme1n1"
        echo "  $0 status"
        echo "  $0 stop"
        echo "  $0 stop nvme1n1"
        echo ""
        echo "Result folder structure:"
        echo "  nvme_stress_result_<product>/"
        echo "    <nvme_device>_<timestamp>/    # Full test results"
        echo "    <nvme_device>_dryrun_<timestamp>/  # Dryrun results"
        exit 1
        ;;
esac
