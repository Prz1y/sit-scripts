#!/bin/bash
# =============================================================================
# DPU NIC Hotplug Stress Test
# Test: Insert 32 NICs then remove, repeated 5 rounds
# Logs: process log + DPU/Host dmesg, messages, mce
# Environment: Run inside DPU OS
# =============================================================================

# ---------- Configurable Parameters ----------
ROUNDS=5                          # Number of rounds
NIC_COUNT=32                      # NICs to add/remove per round
DPU_OPERATION=./dpu_operation     # Path to dpu_operation binary
IPMI_HOST=169.254.100.4           # Host IPMI address
IPMI_USER=ADMIN
IPMI_PASS="${IPMI_PASS:?Set IPMI_PASS env var}"
IPMI_CMD="ipmitool -I lanplus -H ${IPMI_HOST} -U ${IPMI_USER} -P ${IPMI_PASS}"

LOG_DIR="./hotplug_stress_logs_$(date +%Y%m%d_%H%M%S)"
PROC_LOG="${LOG_DIR}/process.log"   # Process execution log
# --------------------------------

# ---------- Colored Output ----------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
log()  { echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${PROC_LOG}"; }
info() { echo -e "${GREEN}[INFO]${NC}  [$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${PROC_LOG}"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  [$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${PROC_LOG}"; }
err()  { echo -e "${RED}[ERROR]${NC} [$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${PROC_LOG}"; }

# ---------- Init Log Directory ----------
mkdir -p "${LOG_DIR}"
info "=========================================================="
info "  DPU NIC Hotplug Stress Test - START"
info "  Rounds: ${ROUNDS}  NICs per round: ${NIC_COUNT}"
info "  Log dir: ${LOG_DIR}"
info "=========================================================="

# ---------- Check Dependencies ----------
check_deps() {
    info "Checking dependencies..."
    if [[ ! -x "${DPU_OPERATION}" ]]; then
        err "Executable not found: ${DPU_OPERATION} - please verify the path."
        exit 1
    fi
    if ! command -v ipmitool &>/dev/null; then
        warn "ipmitool not found - host log collection will be skipped."
        SKIP_IPMI=1
    else
        # Test IPMI connectivity
        if ! ${IPMI_CMD} chassis status &>/dev/null; then
            warn "IPMI connection failed (${IPMI_HOST}) - host log collection will be skipped."
            SKIP_IPMI=1
        else
            info "IPMI connection OK."
            SKIP_IPMI=0
        fi
    fi
}

# ---------- Collect DPU Local Logs ----------
collect_dpu_logs() {
    local tag="$1"       # e.g. "round1_pre_add"
    local dir="${LOG_DIR}/dpu_${tag}"
    mkdir -p "${dir}"
    info "[DPU logs] Collecting stage: ${tag}"

    dmesg --time-format iso > "${dir}/dmesg.log" 2>&1 || \
        dmesg > "${dir}/dmesg.log" 2>&1

    if [[ -f /var/log/messages ]]; then
        cp /var/log/messages "${dir}/messages.log"
    elif [[ -f /var/log/syslog ]]; then
        cp /var/log/syslog "${dir}/messages.log"
    else
        warn "messages/syslog not found"
    fi

    # MCE log (if mcelog available)
    if command -v mcelog &>/dev/null; then
        mcelog --client > "${dir}/mce.log" 2>&1 \
            || warn "mcelog collection failed (no MCE records?)"
    elif [[ -f /var/log/mcelog ]]; then
        cp /var/log/mcelog "${dir}/mce.log"
    else
        echo "mcelog not available and /var/log/mcelog not found" > "${dir}/mce.log"
    fi
}

# ---------- Collect Host Logs (via IPMI / SSH) ----------
collect_host_logs() {
    local tag="$1"
    local dir="${LOG_DIR}/host_${tag}"
    mkdir -p "${dir}"

    if [[ "${SKIP_IPMI}" == "1" ]]; then
        warn "[Host logs] IPMI unavailable, skipping (${tag})"
        return
    fi

    info "[Host logs] Collecting stage: ${tag}"

    # SEL - System Event Log
    ${IPMI_CMD} sel list > "${dir}/ipmi_sel.log" 2>&1 \
        && info "  - IPMI SEL collected" \
        || warn "  - IPMI SEL collection failed"

    # Sensor status
    ${IPMI_CMD} sensor list > "${dir}/ipmi_sensor.log" 2>&1 \
        && info "  - IPMI Sensor collected" \
        || warn "  - IPMI Sensor collection failed"

    # Chassis status
    ${IPMI_CMD} chassis status > "${dir}/ipmi_chassis_status.log" 2>&1

    # ---------------------------------------------------------------
    # Host dmesg / messages / mce require SSH access.
    # If DPU and Host share SSH trust, uncomment and set HOST_SSH below:
    # HOST_SSH="root@<host-mgmt-ip>"
    # ssh ${HOST_SSH} "dmesg --time-format iso" > "${dir}/host_dmesg.log" 2>&1
    # ssh ${HOST_SSH} "cat /var/log/messages"   > "${dir}/host_messages.log" 2>&1
    # ssh ${HOST_SSH} "mcelog --client"         > "${dir}/host_mce.log" 2>&1
    # ---------------------------------------------------------------
    warn "  Host dmesg/messages/mce require SSH - set HOST_SSH variable and uncomment above."
}

# ---------- Hotplug Operations ----------
# Run one dpu_operation call; detect failure via exit code OR "ERROR:" in output
_run_op() {
    local choice="$1"
    local label="$2"
    local output
    output=$(echo "${choice}" | ${DPU_OPERATION} 2>&1)
    local rc=$?
    # Always print output to screen and log
    echo "${output}" | tee -a "${PROC_LOG}"
    # Fail if non-zero exit OR output contains ERROR keyword
    if [[ ${rc} -ne 0 ]] || echo "${output}" | grep -q 'ERROR:'; then
        err "  Operation '${label}' failed (exit=${rc})"
        return 1
    fi
    return 0
}

do_add() {
    local round="$1"
    info "[Round ${round}] Adding ${NIC_COUNT} NICs..."
    local fail=0
    for i in $(seq 1 ${NIC_COUNT}); do
        if ! _run_op "1" "add NIC #${i}"; then
            (( fail++ ))
        fi
    done
    if [[ ${fail} -eq 0 ]]; then
        info "[Round ${round}] Add complete - all succeeded (${NIC_COUNT}/${NIC_COUNT})"
    else
        warn "[Round ${round}] Add complete - ${fail} failed"
    fi
    return ${fail}
}

do_remove() {
    local round="$1"
    info "[Round ${round}] Removing ${NIC_COUNT} NICs..."
    local fail=0
    for i in $(seq 1 ${NIC_COUNT}); do
        if ! _run_op "2" "remove NIC #${i}"; then
            (( fail++ ))
        fi
    done
    if [[ ${fail} -eq 0 ]]; then
        info "[Round ${round}] Remove complete - all succeeded (${NIC_COUNT}/${NIC_COUNT})"
    else
        warn "[Round ${round}] Remove complete - ${fail} failed"
    fi
    return ${fail}
}

# ---------- Main ----------
main() {
    check_deps

    # Baseline logs before test
    collect_dpu_logs  "baseline"
    collect_host_logs "baseline"

    local total_fail=0

    for round in $(seq 1 ${ROUNDS}); do
        info "=========================================================="
        info "  Round ${round} / ${ROUNDS} - START"
        info "=========================================================="

        # --- Add NICs ---
        do_add ${round}
        local add_fail=$?

        sleep 2   # Wait for system to settle

        # --- Snapshot after add ---
        collect_dpu_logs  "round${round}_post_add"
        collect_host_logs "round${round}_post_add"

        # --- Remove NICs ---
        do_remove ${round}
        local rm_fail=$?

        sleep 2

        # --- Snapshot after remove ---
        collect_dpu_logs  "round${round}_post_remove"
        collect_host_logs "round${round}_post_remove"

        (( total_fail += add_fail + rm_fail ))
        info "  Round ${round} done (failures this round: $((add_fail + rm_fail)))"
    done

    # Final logs after test
    collect_dpu_logs  "final"
    collect_host_logs "final"

    info "=========================================================="
    info "  Test complete"
    info "  Total failed operations: ${total_fail}"
    info "  All logs saved to: ${LOG_DIR}/"
    info "=========================================================="

    if [[ ${total_fail} -gt 0 ]]; then
        err "Test finished with failures - please review logs."
        exit 1
    else
        info "All operations succeeded - test passed."
        exit 0
    fi
}

main "$@"
