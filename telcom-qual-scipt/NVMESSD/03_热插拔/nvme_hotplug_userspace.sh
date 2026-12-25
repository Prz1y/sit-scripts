#!/bin/bash
# User-space workflows for workbook SSD test rows 65 and 66.
# Sourced by nvme_hotplug_unified_v2.sh; binds only explicitly selected PCI BDFs.

declare -a US_BDFS US_SNS US_MODELS US_SLOTS US_POWERS US_PORTS
declare -A RESULT_OVERALL US_ORIGINAL_DRIVERS
US_ACTIVE_KEY=""
US_PHASE=""
US_LOOP=0
US_INDEX=0
US_LOOP_DIR=""
US_RESTORE_PENDING=false
US_HW_ACTIVE=false
US_HW_PORT=""
US_HW_SAVED_CTL=""
US_HW_DIR=""
US_HW_BDF=""
US_HW_SERVICE=""

us_driver() {
    local path
    path=$(readlink -f "/sys/bus/pci/devices/$1/driver") || return 1
    [[ -d "$path" ]] || return 1
    basename "$path"
}

us_wait_present() {
    local bdf=$1 driver=$2 count
    for ((count=0; count<60; count++)); do
        if [[ -e "/sys/bus/pci/devices/$bdf" ]]; then
            if [[ "$driver" == any || "$(us_driver "$bdf")" == "$driver" ]]; then return 0; fi
        fi
        sleep 1
    done
    log_run "Expected PCI function/driver not found: $bdf $driver"
    return 1
}

us_probe_driver() {
    local bdf=$1 wanted=$2 path="/sys/bus/pci/devices/$1"
    printf '%s\n' "$wanted" > "$path/driver_override" || return 1
    if [[ -L "$path/driver" ]]; then
        if ! printf '%s\n' "$bdf" > "$path/driver/unbind"; then
            printf '\n' > "$path/driver_override" || :
            return 1
        fi
    fi
    if ! printf '%s\n' "$bdf" > /sys/bus/pci/drivers_probe; then
        printf '\n' > "$path/driver_override" || :
        return 1
    fi
    printf '\n' > "$path/driver_override" || return 1
    us_wait_present "$bdf" "$wanted"
}

us_bind_driver() {
    local bdf=$1 wanted=$2 current group member dev ns name
    [[ "$wanted" == nvme || "$wanted" == vfio-pci ]] || return 1
    [[ -e "/sys/bus/pci/devices/$bdf" ]] || return 1
    current=$(us_driver "$bdf" || true)
    [[ "$current" == "$wanted" ]] && return 0
    [[ -z "$current" || "$current" == nvme || "$current" == vfio-pci ]] || return 1
    # Existing test partitions are allowed; mounted/in-use namespaces are not.
    for ns in /sys/bus/pci/devices/"$bdf"/nvme/nvme*/nvme*n*; do
        [[ -f "$ns/dev" ]] || continue
        dev="/dev/${ns##*/}"
        [[ -z "$("$TOOL_LSBLK" -nr -o MOUNTPOINTS "$dev" | tr -d '[:space:]')" ]] || return 1
        while read -r name; do
            [[ -z "$(find "/sys/class/block/$name/holders" -mindepth 1 -maxdepth 1 -print -quit)" ]] || return 1
        done < <("$TOOL_LSBLK" -nr -o NAME "$dev")
    done
    if [[ "$wanted" == vfio-pci ]]; then
        group=$(readlink -f "/sys/bus/pci/devices/$bdf/iommu_group") || return 1
        [[ -d "$group/devices" ]] || { log_run "No IOMMU group for $bdf"; return 1; }
        for member in "$group"/devices/*; do
            [[ "${member##*/}" == "$bdf" || ! -L "$member/driver" || "$(us_driver "${member##*/}")" == vfio-pci ]] || {
                log_run "IOMMU group contains another active driver: ${member##*/}"
                return 1
            }
        done
    fi
    modprobe "$wanted" || return 1
    printf '%s|BDF=%s|From=%s|To=%s|Method=driver_override+drivers_probe\n' \
        "$(date -Is)" "$bdf" "${current:-unbound}" "$wanted" >> "$OUTPUT_DIR/driver_transitions.log"
    if ! us_probe_driver "$bdf" "$wanted"; then
        if [[ -n "$current" ]]; then us_probe_driver "$bdf" "$current" || log_run "Driver restoration failed: $bdf $current"; fi
        return 1
    fi
    log_run "Driver transition: BDF=$bdf ${current:-unbound} -> $wanted"
}

us_identify_bdf() {
    local bdf=$1 expected=$2 serial_file count=0
    us_bind_driver "$bdf" nvme || return 1
    udevadm settle --timeout=30 || return 1
    US_DETECTED_SN=""
    US_DETECTED_MODEL=""
    for serial_file in /sys/bus/pci/devices/"$bdf"/nvme/nvme*/serial; do
        [[ -r "$serial_file" ]] || continue
        IFS=$' \t' read -r US_DETECTED_SN < "$serial_file"
        IFS=$' \t' read -r US_DETECTED_MODEL < "${serial_file%/serial}/model"
        ((count++))
    done
    [[ "$count" == 1 && -n "$US_DETECTED_SN" ]] || { log_run "NVMe identity unavailable for $bdf"; return 1; }
    if [[ "$expected" != N/A && "$expected" != "$US_DETECTED_SN" ]]; then
        log_run "SN mismatch at $bdf: expected=$expected actual=$US_DETECTED_SN"
        return 1
    fi
}

restore_userspace_bindings() {
    local bdf rc=0
    $US_RESTORE_PENDING || return 0
    for bdf in "${!US_ORIGINAL_DRIVERS[@]}"; do
        if [[ ! -e "/sys/bus/pci/devices/$bdf" ]]; then us_wait_present "$bdf" any || rc=1; fi
        if [[ -e "/sys/bus/pci/devices/$bdf" ]]; then
            us_bind_driver "$bdf" "${US_ORIGINAL_DRIVERS[$bdf]}" || rc=1
        else
            log_run "Cannot restore absent BDF: $bdf"
            rc=1
        fi
    done
    ((rc == 0)) && US_RESTORE_PENDING=false
    return "$rc"
}

us_wait_link() {
    local port=$1 wanted=$2 limit=$3 record=$4 value active deadline=$((SECONDS + $3))
    while ((SECONDS < deadline)); do
        value=$(setpci -s "$port" CAP_EXP+12.w) || return 1
        [[ "$value" =~ ^[[:xdigit:]]{4}$ && "$value" != ffff ]] || return 1
        active=$(((16#$value & 0x2000) != 0))
        if [[ "$active" == "$wanted" ]]; then
            printf '%s|Port=%s|LinkStatus=%s|DLActive=%s\n' "$(date -Is)" "$port" "$value" "$active" >> "$record"
            return 0
        fi
        sleep 0.2
    done
    log_run "Physical PCIe link did not become $wanted at $port within ${limit}s"
    return 1
}

us_hardware_power_write() {
    local value=$1 port=$2 dir=$3 label=$4 bits=0400 actual register deadline=$((SECONDS + 10))
    [[ "$value" == 1 ]] && bits=0000
    printf 'Requested=%s Port=%s Backend=pcie_slot_control Started=%s\n' \
        "$value" "$port" "$(date -Is)" > "$dir/power_write_$label.status"
    printf '%s|setpci -s %s CAP_EXP+18.w=%s:0400\n' "$(date -Is)" "$port" "$bits" >> "$dir/power_actions.txt"
    setpci -s "$port" "CAP_EXP+18.w=$bits:0400" || return 1
    while ((SECONDS < deadline)); do
        register=$(setpci -s "$port" CAP_EXP+18.w) || return 1
        [[ "$register" =~ ^[[:xdigit:]]{4}$ && "$register" != ffff ]] || return 1
        actual=$(((16#$register & 0x0400) == 0))
        if [[ "$actual" == "$value" ]]; then
            printf 'WriteExit=0\nVerifiedPower=%s Time=%s SlotControl=%s\n' \
                "$actual" "$(date -Is)" "$register" >> "$dir/power_write_$label.status"
            return 0
        fi
        sleep 0.2
    done
    POWER_CONTROL_ERROR="Hardware_power_state_timeout_$label"
    return 1
}

us_begin_hardware_cycle() {
    local port=$1 dir=$2 service
    US_HW_PORT=$port
    US_HW_DIR=$dir
    US_HW_BDF=${US_BDFS[$US_INDEX]}
    US_HW_SERVICE=""
    US_HW_SAVED_CTL=$(setpci -s "$port" CAP_EXP+18.w) || return 1
    [[ "$US_HW_SAVED_CTL" =~ ^[[:xdigit:]]{4}$ && "$US_HW_SAVED_CTL" != ffff ]] || return 1
    for service in /sys/bus/pci_express/drivers/pciehp/"$port":pcie*; do
        [[ -L "$service" ]] || continue
        [[ -z "$US_HW_SERVICE" ]] || return 1
        US_HW_SERVICE=${service##*/}
    done
    [[ -n "$US_HW_SERVICE" ]] || { log_run "No selected-port hotplug service: $port"; return 1; }
    US_HW_ACTIVE=true
    printf 'Port=%s\nOriginalSlotControl=%s\nHotplugService=%s\n' "$port" "$US_HW_SAVED_CTL" "$US_HW_SERVICE" > "$dir/hardware_power_policy.txt"
    # Quiesce this port's hotplug service so it cannot automatically power on
    # a physically present card during the simulated removal interval.
    printf '%s\n' "$US_HW_SERVICE" > /sys/bus/pci_express/drivers/pciehp/unbind || return 1
    printf 'HotplugServicePaused=%s\n' "$(date -Is)" >> "$dir/hardware_power_policy.txt"
    us_hardware_power_write 0 "$port" "$dir" userspace_poweroff
}

restore_userspace_power() {
    local rc=0 current_ctl
    $US_HW_ACTIVE || return 0
    us_hardware_power_write 1 "$US_HW_PORT" "$US_HW_DIR" userspace_restore_on || rc=1
    us_wait_link "$US_HW_PORT" 1 60 "$US_HW_DIR/physical_link_events.txt" || rc=1
    if ((rc == 0)); then
        # The SPDK owner has exited. Retire its old PCI object and enumerate
        # the power-cycled device before restoring normal hotplug handling.
        if [[ -e "/sys/bus/pci/devices/$US_HW_BDF" ]]; then
            printf '1\n' > "/sys/bus/pci/devices/$US_HW_BDF/remove" || rc=1
        fi
        printf '1\n' > "/sys/bus/pci/devices/$US_HW_PORT/rescan" || rc=1
        udevadm settle --timeout=30 || rc=1
    fi
    if [[ ! -L "/sys/bus/pci_express/devices/$US_HW_SERVICE/driver" ]]; then
        printf '%s\n' "$US_HW_SERVICE" > /sys/bus/pci_express/drivers/pciehp/bind || rc=1
    fi
    current_ctl=$(setpci -s "$US_HW_PORT" CAP_EXP+18.w) || rc=1
    printf 'HotplugServiceRestored=%s SlotControl=%s\n' "$(date -Is)" "$current_ctl" >> "$US_HW_DIR/hardware_power_policy.txt"
    if [[ -L "/sys/bus/pci_express/drivers/pciehp/$US_HW_SERVICE" ]]; then US_HW_ACTIVE=false; fi
    return "$rc"
}

us_crash_snapshot() {
    local output=$1
    if [[ -d /var/crash ]]; then
        find /var/crash -type f -printf '%p|%s|%T@\n' | sort > "$output"
    else
        : > "$output"
    fi
}

us_capture() {
    local stage=$1 dir=$2 bdf=$3 rc=0
    dmesg > "$dir/${stage}_dmesg.log" 2>&1 || rc=1
    "$TOOL_IPMITOOL" sel elist > "$dir/${stage}_bmc_sel.log" 2>&1 || rc=1
    "$TOOL_LSPCI" -vvv -s "$bdf" > "$dir/${stage}_lspci.txt" 2>&1 || rc=1
    "$TOOL_NVME" list > "$dir/${stage}_nvme_list.txt" 2>&1 || rc=1
    printf 'BDF=%s\nDriver=%s\nTime=%s\nExecutionMethod=%s\n' "$bdf" "$(us_driver "$bdf")" "$(date -Is)" "$RESULT_METHOD" > "$dir/${stage}_driver.txt"
    us_crash_snapshot "$dir/${stage}_crash.txt" || rc=1
    return "$rc"
}

us_result() {
    local result=$1 reason=$2 bdf=${US_BDFS[$US_INDEX]} sn=${US_SNS[$US_INDEX]} slot=${US_SLOTS[$US_INDEX]}
    RESULT_OVERALL["${US_PHASE}_${US_INDEX}_${US_LOOP}"]="$result"
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$US_LOOP" N/A "$slot" "$bdf" "$sn" "${US_MODELS[$US_INDEX]:-N/A}" "userspace_${IO_MODE}IO" "$result" N/A N/A N/A N/A "$reason" "$RESULT_METHOD" "$US_PHASE" >> "$CSV_FILE"
    log_summary "SN=$sn BDF=$bdf Slot=$slot Phase=$US_PHASE Cycle=$US_LOOP/$LOOPS $result $reason"
    if [[ -n "$US_LOOP_DIR" && -d "$US_LOOP_DIR" ]]; then
        printf 'Finished=%s\nResult=%s\nDetails=%s\n' "$(date -Is)" "$result" "$reason" >> "$US_LOOP_DIR/identity.txt"
    fi
    US_ACTIVE_KEY=""
}

us_preflight_fail() {
    local reason=$1 idx bdf path_id
    US_PHASE=preflight
    US_LOOP=0
    for ((idx=0; idx<TOTAL_DEVS; idx++)); do
        US_INDEX=$idx
        bdf=${US_BDFS[$idx]}
        path_id=${bdf//[^a-zA-Z0-9_-]/_}
        US_LOOP_DIR="$OUTPUT_DIR/Drive_${path_id}/Phase_preflight/Loop_0"
        mkdir -p "$US_LOOP_DIR" || return 1
        printf 'SN=%s\nBDF=%s\nSlot=%s\nCase=%s\nPhase=preflight\nExecutionMethod=%s\nStarted=%s\n' \
            "${US_SNS[$idx]}" "$bdf" "${US_SLOTS[$idx]}" "$CASE_ID" "$RESULT_METHOD" "$(date -Is)" > "$US_LOOP_DIR/identity.txt"
        printf 'DependencyCheck=FAIL\nReason=%s\n' "$reason" > "$US_LOOP_DIR/preflight_failure.txt"
        US_ACTIVE_KEY="preflight_${idx}_0"
        us_result FAIL "$reason"
    done
    return 2
}

generate_summary() {
    local key pass=0 fail=0 attempted=0 phases=1
    [[ "$IO_MODE" == without ]] && phases=2
    if [[ -n "$US_ACTIVE_KEY" ]]; then us_result FAIL Execution_incomplete; fi
    for key in "${!RESULT_OVERALL[@]}"; do
        ((attempted++))
        if [[ "${RESULT_OVERALL[$key]}" == PASS ]]; then ((pass++)); else ((fail++)); fi
    done
    {
        echo 'RESULT SUMMARY'
        echo "Test Mode: userspace / $IO_MODE IO"
        echo "Execution method: $RESULT_METHOD"
        echo "Binding method: script_sysfs"
        echo "Loops per device per phase: $LOOPS"
        echo "Expected cycles: $((TOTAL_DEVS * LOOPS * phases))"
        echo "Attempted cycles: $attempted"
        echo "Not attempted: $((TOTAL_DEVS * LOOPS * phases - attempted))"
        echo "PASS: $pass"
        echo "FAIL: $fail"
        for key in "${!RESULT_OVERALL[@]}"; do echo "$key ${RESULT_OVERALL[$key]}"; done
    } | tee "$OUTPUT_DIR/final_summary.txt"
    TOTAL_FAIL=$fail
    SUMMARY_WRITTEN=true
}

us_hotplug() {
    local bdf=$1 dir=$2 count=0 power=${US_POWERS[$US_INDEX]} port=${US_PORTS[$US_INDEX]}
    echo "ACTION: PULL DRIVE NOW | BDF=$bdf SN=${US_SNS[$US_INDEX]} Slot=${US_SLOTS[$US_INDEX]}"
    if [[ "$OPERATION" == powercycle ]]; then
        if [[ "$IO_MODE" == with ]]; then
            us_begin_hardware_cycle "$port" "$dir" || return 1
        else
            POWER_OFF_PATH="$power"
            slot_power_write 0 "$power" "$dir" userspace_poweroff || return 1
        fi
        printf '%s|powercycle|%s|off\n' "$(date -Is)" "$power" >> "$dir/power_actions.txt"
    fi
    if [[ "$IO_MODE" == with ]]; then
        us_wait_link "$port" 0 60 "$dir/physical_link_events.txt" || return 1
    else
        while [[ -e "/sys/bus/pci/devices/$bdf" ]]; do
            sleep 1
            ((count++))
            ((count < 60)) || { log_run "BDF did not disappear: $bdf"; return 1; }
        done
    fi
    printf 'Removed=%s\n' "$(date -Is)" >> "$dir/identity.txt"
    sleep 10
    echo "ACTION: INSERT DRIVE NOW | BDF=$bdf SN=${US_SNS[$US_INDEX]} Slot=${US_SLOTS[$US_INDEX]}"
    if [[ "$OPERATION" == powercycle ]]; then
        local still_off
        if [[ "$IO_MODE" == with ]]; then
            still_off=$(setpci -s "$port" CAP_EXP+18.w) || return 1
            ((16#$still_off & 0x0400)) && still_off=yes || still_off=no
        else
            [[ "$(cat "$power")" == 0 ]] && still_off=yes || still_off=no
        fi
        [[ "$still_off" == yes ]] || {
            POWER_CONTROL_ERROR=Slot_power_reenabled_before_insert
            log_run "Slot powered on during the requested off interval: $bdf"
            return 1
        }
        if [[ "$IO_MODE" == with ]]; then
            us_hardware_power_write 1 "$port" "$dir" userspace_poweron || return 1
        else
            slot_power_write 1 "$power" "$dir" userspace_poweron || return 1
            POWER_OFF_PATH=""
        fi
        printf '%s|powercycle|%s|on\n' "$(date -Is)" "$power" >> "$dir/power_actions.txt"
    fi
    if [[ "$IO_MODE" == with ]]; then
        us_wait_link "$port" 1 60 "$dir/physical_link_events.txt" || return 1
        printf 'PhysicalLinkUp=%s\n' "$(date -Is)" >> "$dir/identity.txt"
    else
        us_wait_present "$bdf" any || return 1
        udevadm settle --timeout=30 || return 1
        printf 'Detected=%s\nDetectedDriver=%s\n' "$(date -Is)" "$(us_driver "$bdf")" >> "$dir/identity.txt"
    fi
    printf 'BindingMethod=script_sysfs\n' >> "$dir/identity.txt"
}

us_start_perf() {
    local bdf=$1 output=$2
    # A PTY preserves SPDK's real periodic IOPS output, which is disabled
    # by the tool when stdout is redirected to a regular file.
    "$TOOL_PYTHON" - "$output" "$SPDK_PERF" "$bdf" <<'PY_SPDK_PTY' &
import datetime, errno, json, os, pty, select, signal, subprocess, sys, time
output, binary, bdf = sys.argv[1:]
master, slave = pty.openpty()
process = subprocess.Popen(
    [binary, '-q', '128', '-s', '1024', '-w', 'randrw', '-M', '70',
     '-t', '600', '-o', '4096', '-r', 'trtype:PCIe traddr:' + bdf],
    stdin=subprocess.DEVNULL, stdout=slave, stderr=slave, start_new_session=True)
os.close(slave)
with open(output + '.pid', 'w') as marker:
    marker.write(str(process.pid) + '\n')
deadline = time.monotonic() + 660
hard_deadline = None
timed_out = False
closed = False

def forward(signum, frame):
    global hard_deadline
    if process.poll() is None:
        try:
            os.killpg(process.pid, signum)
        except ProcessLookupError:
            pass
        hard_deadline = time.monotonic() + (10 if signum == signal.SIGINT else 1)

signal.signal(signal.SIGINT, forward)
signal.signal(signal.SIGTERM, forward)
try:
    with open(output, 'wb', buffering=0) as log:
        while process.poll() is None or not closed:
            now = time.monotonic()
            if now >= deadline and not timed_out:
                timed_out = True
                forward(signal.SIGINT, None)
            if hard_deadline is not None and now >= hard_deadline and process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL)
                hard_deadline = None
            if closed:
                time.sleep(0.1)
                continue
            ready, _, _ = select.select([master], [], [], 0.2)
            if ready:
                try:
                    data = os.read(master, 65536)
                except OSError as exc:
                    if exc.errno != errno.EIO:
                        raise
                    data = b''
                if data:
                    log.write(data)
                else:
                    closed = True
    rc = process.wait()
finally:
    if process.poll() is None:
        os.killpg(process.pid, signal.SIGKILL)
        process.wait()
    os.close(master)
with open(output + '.exit', 'w') as marker:
    json.dump({'pid': process.pid, 'child_exit': rc, 'timed_out': timed_out,
               'finished': datetime.datetime.now().astimezone().isoformat()}, marker)
sys.exit(124 if timed_out else rc if rc >= 0 else 128 - rc)
PY_SPDK_PTY
    TARGET_FIO_PID=$!
    printf 'pid=%s|bdf=%s|log=%s\n' "$TARGET_FIO_PID" "$bdf" "$output" >> "$US_LOOP_DIR/spdk_processes.txt"
}

us_wait_perf_start() {
    local output=$1 count
    for ((count=0; count<60; count++)); do
        kill -0 "$TARGET_FIO_PID" 2>/dev/null || return 1
        if grep -E '[1-9][0-9]*[[:space:]]+IOPS,' "$output" >/dev/null; then return 0; fi
        sleep 1
    done
    log_run "Nonzero SPDK I/O progress was not observed; inspect $output"
    return 1
}

us_check_perf() {
    "$TOOL_PYTHON" - "$1" "${2:-complete}" <<'PY_PERF'
import re, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read().replace('\r', '\n')
values = [float(x) for x in re.findall(r"^\s*Total\s*:\s*([0-9]+(?:\.[0-9]+)?)", text, re.M)]
progress = [int(x) for x in re.findall(r"([0-9]+)\s+IOPS,", text)]
print("SPDK Total IOPS:", values)
print("SPDK periodic IOPS:", progress)
valid = bool(values) and all(x > 0 for x in values)
if sys.argv[2] == 'interrupted':
    valid = valid or any(x > 0 for x in progress)
sys.exit(0 if valid else 1)
PY_PERF
}

us_cycle() {
    local bdf=${US_BDFS[$US_INDEX]} initial_driver=vfio-pci evidence_ok=true rc
    [[ "$US_PHASE" == manual_switch && "$US_LOOP" -gt 1 ]] && initial_driver=nvme
    # Different drives can start manual switching after the previous drive already ended in nvme.
    if [[ "$US_PHASE" == manual_switch ]]; then
        local current_driver=$(us_driver "$bdf")
        [[ "$current_driver" == nvme || "$current_driver" == vfio-pci ]] || return 1
    else
        us_wait_present "$bdf" "$initial_driver" || return 1
    fi
    us_capture 01 "$US_LOOP_DIR" "$bdf" || evidence_ok=false
    if [[ "$US_PHASE" == io_restart ]]; then
        us_start_perf "$bdf" "$US_LOOP_DIR/spdk_before.log"
        us_wait_perf_start "$US_LOOP_DIR/spdk_before.log" || return 1
    fi
    us_hotplug "$bdf" "$US_LOOP_DIR" || return 1
    if [[ "$US_PHASE" == io_restart ]]; then
        # The old SPDK process must release its VFIO handles before rebinding.
        stop_owned_fio "$TARGET_FIO_PID" "$US_LOOP_DIR/spdk_before_exit.txt" || return 1
        TARGET_FIO_PID=""
        restore_userspace_power || return 1
        us_wait_present "$bdf" nvme || return 1
        printf 'OSDetectedAfterRelease=%s\n' "$(date -Is)" >> "$US_LOOP_DIR/identity.txt"
        us_check_perf "$US_LOOP_DIR/spdk_before.log" interrupted > "$US_LOOP_DIR/spdk_before_check.txt" 2>&1 || return 1
    fi
    us_identify_bdf "$bdf" "${US_SNS[$US_INDEX]}" || return 1
    printf 'ReinsertedSN=%s\nReinsertedModel=%s\n' "$US_DETECTED_SN" "$US_DETECTED_MODEL" >> "$US_LOOP_DIR/identity.txt"
    us_bind_driver "$bdf" vfio-pci || return 1
    us_capture 04 "$US_LOOP_DIR" "$bdf" || evidence_ok=false
    if [[ "$US_PHASE" == manual_switch ]]; then
        us_bind_driver "$bdf" nvme || return 1
        us_capture 05 "$US_LOOP_DIR" "$bdf" || evidence_ok=false
    elif [[ "$US_PHASE" == io_restart ]]; then
        # The restarted run keeps the sheet's full -t 600; no reduced formal duration.
        us_start_perf "$bdf" "$US_LOOP_DIR/spdk_after.log"
        wait "$TARGET_FIO_PID"
        rc=$?
        printf 'ExitCode=%s\n' "$rc" > "$US_LOOP_DIR/spdk_after_exit.txt"
        TARGET_FIO_PID=""
        ((rc == 0)) || return 1
        us_check_perf "$US_LOOP_DIR/spdk_after.log" > "$US_LOOP_DIR/spdk_after_check.txt" 2>&1 || return 1
    fi
    us_capture 06 "$US_LOOP_DIR" "$bdf" || evidence_ok=false
    comm -13 "$OUTPUT_DIR/initial_crash.txt" "$US_LOOP_DIR/06_crash.txt" > "$US_LOOP_DIR/06_new_crash.txt" || evidence_ok=false
    [[ ! -s "$US_LOOP_DIR/06_new_crash.txt" ]] || { us_result FAIL New_crash_artifact; return 0; }
    if $evidence_ok; then us_result PASS None; else us_result FAIL Evidence_Collection_Failed; fi
}

run_userspace_suite() {
    local bdf dev sn phase driver slot power
    TOTAL_DEVS=0
    { uname -a; cat /proc/cmdline; "$TOOL_LSPCI" -tv; "$TOOL_IPMITOOL" mc info; } > "$OUTPUT_DIR/environment.txt" 2>&1
    local missing=""
    for us_tool in find sort comm modprobe tr; do
        if ! resolve_tool "$us_tool" >/dev/null; then
            [[ -z "$missing" ]] || missing="$missing,"
            missing+="$us_tool"
        fi
    done
    if [[ -n "$BDFS" ]]; then
        IFS=',' read -ra US_BDFS <<< "$BDFS"
        for bdf in "${US_BDFS[@]}"; do
            US_SNS+=(N/A)
        done
    else
        IFS=',' read -ra us_names <<< "$DEVICES"
        for dev in "${us_names[@]}"; do
            [[ -b "/dev/$dev" ]] || { log_run "Initial kernel namespace not found: $dev; use --bdfs for already bound VFIO devices"; return 2; }
            bdf=$(get_bdf "$dev") || return 2
            sn=$("$TOOL_LSBLK" -dn -o SERIAL "/dev/$dev")
            [[ -n "$sn" ]] || sn="BDF_${bdf//:/_}"
            US_BDFS+=("$bdf"); US_SNS+=("$sn")
        done
    fi
    for ((US_INDEX=0; US_INDEX<${#US_BDFS[@]}; US_INDEX++)); do US_BDFS[$US_INDEX]=${US_BDFS[$US_INDEX],,}; done
    TOTAL_DEVS=${#US_BDFS[@]}
    ((TOTAL_DEVS > 0)) || return 2
    declare -A us_seen
    for bdf in "${US_BDFS[@]}"; do
        [[ -e "/sys/bus/pci/devices/$bdf" && -z "${us_seen[$bdf]:-}" ]] || { log_run "Missing or duplicate BDF: $bdf"; return 2; }
        us_seen[$bdf]=1
        driver=$(us_driver "$bdf")
        [[ "$driver" == nvme || "$driver" == vfio-pci ]] || { log_run "Unexpected initial driver: $bdf $driver"; return 2; }
        US_ORIGINAL_DRIVERS[$bdf]=$driver
        US_SLOTS+=("$(get_physical_slot "$bdf")")
        power=N/A
        if [[ "$OPERATION" == powercycle ]]; then power=$(find_slot_power "$bdf") || return 2; fi
        US_POWERS+=("$power")
    done
    if [[ "$IO_MODE" == with && ! -x "$SPDK_PERF" ]]; then
        [[ -z "$missing" ]] || missing="$missing,"
        missing+="SPDK perf ($SPDK_PERF)"
    fi
    if [[ -n "$missing" ]]; then
        log_run "BLOCKED USER-SPACE DEPENDENCIES: $missing"
        us_preflight_fail "$missing"
        return $?
    fi
    for bdf in "${US_BDFS[@]}"; do
        if [[ "$IO_MODE" == with ]]; then
            resolve_tool setpci >/dev/null || return 2
            local port parent_child slot_cap link_cap
            port=$(basename "$(dirname "$(readlink -f "/sys/bus/pci/devices/$bdf")")")
            [[ "$port" =~ ^[[:xdigit:]]{4}:[[:xdigit:]]{2}:[[:xdigit:]]{2}\.[0-7]$ ]] || return 2
            for parent_child in /sys/bus/pci/devices/"$port"/????:??:??.?; do
                [[ ! -d "$parent_child" || "${parent_child##*/}" == "$bdf" ]] || {
                    log_run "Upstream port controls another PCI function: $parent_child"; return 2;
                }
            done
            link_cap=$(setpci -s "$port" CAP_EXP+0c.l) || return 2
            [[ "$link_cap" =~ ^[[:xdigit:]]{8}$ && "$link_cap" != ffffffff ]] || return 2
            ((16#$link_cap & 0x00100000)) || { log_run "Port cannot report physical link state: $port"; return 2; }
            if [[ "$OPERATION" == powercycle ]]; then
                slot_cap=$(setpci -s "$port" CAP_EXP+14.l) || return 2
                [[ "$slot_cap" =~ ^[[:xdigit:]]{8}$ && "$slot_cap" != ffffffff ]] || return 2
                ((16#$slot_cap & 0x2)) || { log_run "Port has no hardware slot power controller: $port"; return 2; }
            fi
            US_PORTS+=("$port")
            printf 'BDF=%s|UpstreamPort=%s|LinkCapability=%s|SlotCapability=%s\n' \
                "$bdf" "$port" "$link_cap" "${slot_cap:-N/A}" >> "$OUTPUT_DIR/physical_port_inventory.txt"
        else
            US_PORTS+=(N/A)
        fi
    done
    US_RESTORE_PENDING=true
    for ((US_INDEX=0; US_INDEX<TOTAL_DEVS; US_INDEX++)); do
        bdf=${US_BDFS[$US_INDEX]}
        us_identify_bdf "$bdf" "${US_SNS[$US_INDEX]}" || return 1
        US_SNS[$US_INDEX]=$US_DETECTED_SN
        US_MODELS[$US_INDEX]=$US_DETECTED_MODEL
        printf 'BDF=%s|SN=%s|Model=%s|Slot=%s|OriginalDriver=%s\n' \
            "$bdf" "$US_DETECTED_SN" "$US_DETECTED_MODEL" "${US_SLOTS[$US_INDEX]}" "${US_ORIGINAL_DRIVERS[$bdf]}" >> "$OUTPUT_DIR/target_inventory.txt"
        us_bind_driver "$bdf" vfio-pci || return 1
    done
    us_crash_snapshot "$OUTPUT_DIR/initial_crash.txt" || return 1
    dmesg -c > "$OUTPUT_DIR/initial_dmesg.log" 2>&1 || return 1
    "$TOOL_IPMITOOL" sel elist > "$OUTPUT_DIR/initial_bmc_sel.log" 2>&1 || return 1
    local -a us_phases
    if [[ "$IO_MODE" == without ]]; then us_phases=(auto_bind manual_switch); else us_phases=(io_restart); fi
    trap 'log_run "Interrupted"; exit 130' INT TERM
    for phase in "${us_phases[@]}"; do
        US_PHASE=$phase
        for ((US_LOOP=1; US_LOOP<=LOOPS; US_LOOP++)); do
            for ((US_INDEX=0; US_INDEX<TOTAL_DEVS; US_INDEX++)); do
                bdf=${US_BDFS[$US_INDEX]}
                local path_id=${bdf//[^a-zA-Z0-9_-]/_}
                US_LOOP_DIR="$OUTPUT_DIR/Drive_${path_id}/Phase_${US_PHASE}/Loop_${US_LOOP}"
                mkdir -p "$US_LOOP_DIR" || return 1
                printf 'SN=%s\nBDF=%s\nSlot=%s\nPhase=%s\nCycle=%s/%s\nExecutionMethod=%s\nStarted=%s\n' \
                    "${US_SNS[$US_INDEX]}" "$bdf" "${US_SLOTS[$US_INDEX]}" "$US_PHASE" "$US_LOOP" "$LOOPS" "$RESULT_METHOD" "$(date -Is)" > "$US_LOOP_DIR/identity.txt"
                printf "Case=%s\n" "$CASE_ID" >> "$US_LOOP_DIR/identity.txt"
                printf "ExecutionMethod=%s\nField observations are recorded externally for this user-space workflow.\n" "$RESULT_METHOD" > "$US_LOOP_DIR/field_observations.txt"
                US_ACTIVE_KEY="${US_PHASE}_${US_INDEX}_${US_LOOP}"
                if ! us_cycle; then
                    us_failure=Execution_incomplete
                    [[ -n "$POWER_CONTROL_ERROR" ]] && us_failure=$POWER_CONTROL_ERROR
                    us_result FAIL "$us_failure"
                    return 1
                fi
            done
        done
    done
    restore_userspace_bindings || return 1
    generate_summary
    (( TOTAL_FAIL == 0 ))
}
