#!/bin/bash
# FW + Driver Upgrade/Downgrade Test - Control Script (v2)
# Runs on WSL, orchestrates test on server via SSH + ipmitool
#
# Structure:
#   test_01_upgrade/  (50520011 -> 00020011) + full verify (items 3-9)
#   test_02_downgrade/ (00020011 -> 50520011) + full verify (items 3-9)
#   test_03_upgrade/   (50520011 -> 00020011) + full verify (items 3-9)

SERVER_IP="${SERVER_IP:-192.168.1.10}"
SERVER_USER=root
: "${SERVER_PASS:?Set SERVER_PASS env var}"
BMC_IP="${BMC_IP:-192.168.1.100}"
BMC_USER=yfadmin
: "${BMC_PASS:?Set BMC_PASS env var}"

FW_DIR=/root/C022014-C02202Q_FW_0x00020011
HELPER=/root/fw_test_helper.sh
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
RESULT_DIR=/root/fw_test_results_$TIMESTAMP

DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true
SDIR="$(cd "$(dirname "$0")" && pwd)"

# ========== SSH/IPMI ==========
ssh_exec() {
    sshpass -p "$SERVER_PASS" ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
        ${SERVER_USER}@${SERVER_IP} "$@"
}
scp_copy() { sshpass -p "$SERVER_PASS" scp -o StrictHostKeyChecking=no "$@"; }

log_msg() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }
log_h1() { echo ""; log_msg "############################################################"; log_msg "# $*"; log_msg "############################################################"; }
log_h2() { echo ""; log_msg "------------------------------------------------------------"; log_msg "  $*"; log_msg "------------------------------------------------------------"; }

run_ssh() { local cmd="$1"; log_msg "SSH: $cmd"; ssh_exec "$cmd"; }

wait_for_ssh() {
    local timeout="${1:-300}"; local elapsed=0
    log_msg "Waiting for SSH (timeout: ${timeout}s)..."
    while [ $elapsed -lt $timeout ]; do
        if ssh_exec "echo ok" >/dev/null 2>&1; then
            log_msg "SSH ready! (${elapsed}s)"
            ensure_helper
            return 0; fi
        sleep 10; elapsed=$((elapsed + 10))
        [ $((elapsed % 60)) -eq 0 ] && log_msg "  waiting... (${elapsed}s)"
    done
    log_msg "ERROR: SSH timeout"; return 1
}

wait_for_ping() {
    local timeout="${1:-120}"; local elapsed=0
    log_msg "Waiting for ping (timeout: ${timeout}s)..."
    while [ $elapsed -lt $timeout ]; do
        ping -c 1 -W 2 "$SERVER_IP" >/dev/null 2>&1 && { log_msg "Ping OK! (${elapsed}s)"; return 0; }
        sleep 5; elapsed=$((elapsed + 5))
    done
    log_msg "ERROR: Ping timeout"; return 1
}

# ========== Test Steps ==========

ensure_helper() {
    if $DRY_RUN; then return 0; fi
    # After reboot, re-verify and re-upload helper if needed
    if ! ssh_exec "test -f $HELPER" >/dev/null 2>&1; then
        log_msg "Helper lost after reboot, re-uploading..."
        scp_copy "$SDIR/fw_test_helper.sh" ${SERVER_USER}@${SERVER_IP}:$HELPER
        run_ssh "chmod +x $HELPER"
    fi
}

do_verify() {
    local outdir="$1"; local desc="$2"
    log_h2 "VERIFY: $desc"
    run_ssh "bash $HELPER verify $outdir"
}

do_flash_direct() {
    local img="$1"; local slot="$2"; local outdir="$3"; local desc="$4"
    log_h2 "FLASH (direct): $desc"
    $DRY_RUN && { log_msg "DRY RUN - skip"; return 0; }
    run_ssh "bash $HELPER flash-direct $img $slot $outdir"
}

do_driver_install() {
    local outdir="$1"
    log_h1 "DRIVER INSTALL"
    $DRY_RUN && { log_msg "DRY RUN - skip"; return 0; }
    run_ssh "bash $HELPER driver-install $outdir"
}

do_driver_uninstall() {
    local outdir="$1"
    log_h1 "DRIVER UNINSTALL"
    $DRY_RUN && { log_msg "DRY RUN - skip"; return 0; }
    run_ssh "bash $HELPER driver-uninstall $outdir"
}

do_reboot() {
    local desc="$1"
    log_h2 "REBOOT: $desc"
    $DRY_RUN && { log_msg "DRY RUN - skip"; return 0; }
    run_ssh "sync; reboot" || true
    sleep 5; wait_for_ssh 600
    log_msg "System back."; sleep 10
}

do_dc_reboot() {
    local desc="$1"
    log_h2 "DC REBOOT: $desc"
    $DRY_RUN && { log_msg "DRY RUN - skip"; return 0; }
    ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus chassis power off
    sleep 10
    ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus chassis power status
    sleep 10
    ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus chassis power on
    sleep 5; wait_for_ping 120; wait_for_ssh 300
    log_msg "System back."; sleep 10
}

do_ac_reboot() {
    local desc="$1"
    log_h2 "AC REBOOT: $desc"
    $DRY_RUN && { log_msg "DRY RUN - skip"; return 0; }
    if ! ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus chassis power cycle 2>&1; then
        log_msg "Power cycle not supported, using off+on..."
        ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus chassis power off
        sleep 15
        ipmitool -H "$BMC_IP" -U "$BMC_USER" -P "$BMC_PASS" -I lanplus chassis power on
    fi
    sleep 5; wait_for_ping 120; wait_for_ssh 300
    log_msg "System back."; sleep 10
}

# ========== One Complete Test Round ==========
# items 3-9 from 测试项2
# Args: $1=ROUND_DIR  $2=IMG_PATH (firmware .img file)

do_test_round() {
    local ROUND_DIR="$1"  # e.g. $RESULT_DIR/test_01_upgrade
    local IMG_PATH="$2"   # firmware image path

    run_ssh "mkdir -p $ROUND_DIR"

    # Step 2: Flash FW to all 3 cards (direct mode)
    for slot in 81:00.0 83:00.0 a1:00.0; do
        do_flash_direct "$IMG_PATH" "$slot" "$ROUND_DIR/step_02_flash_${slot//:/.}" "flash FW $slot"
    done

    # Step 3-5: lspci / ifconfig / ethtool
    do_verify "$ROUND_DIR/step_03_verify_after_flash" "items 3-5: lspci/ifconfig/ethtool after flash"

    # Step 6: reboot + verify (message/BMC + NIC info)
    do_reboot "item 6: single reboot"
    do_verify "$ROUND_DIR/step_06_verify_after_reboot" "item 6: after reboot, check message/BMC/NIC"

    # Step 7: reboot x3
    for i in 1 2 3; do
        do_reboot "item 7: reboot $i/3"
        do_verify "$ROUND_DIR/step_07_reboot_${i}_verify" "item 7: reboot $i/3 verify"
    done

    # Step 8: DC x3
    for i in 1 2 3; do
        do_dc_reboot "item 8: DC $i/3"
        do_verify "$ROUND_DIR/step_08_dc_${i}_verify" "item 8: DC $i/3 verify"
    done

    # Step 9: AC x3
    for i in 1 2 3; do
        do_ac_reboot "item 9: AC $i/3"
        do_verify "$ROUND_DIR/step_09_ac_${i}_verify" "item 9: AC $i/3 verify"
    done
}

# ========== Main ==========

main() {
    log_msg "FW Test Started: $(date)"
    log_msg "Server: $SERVER_IP  BMC: $BMC_IP"
    log_msg "Results: $RESULT_DIR"
    $DRY_RUN && log_msg "MODE: DRY RUN"
# Upload helper (to /root/ so it survives reboots)
    scp_copy "$SDIR/fw_test_helper.sh" ${SERVER_USER}@${SERVER_IP}:$HELPER
    run_ssh "chmod +x $HELPER"
    run_ssh "mkdir -p $RESULT_DIR"

    # ======== Baseline ========
    log_h1 "BASELINE"
    do_verify "$RESULT_DIR/00_baseline" "baseline before test"

    # ======== Driver Install ========
    do_driver_install "$RESULT_DIR/driver_install"
    do_verify "$RESULT_DIR/driver_install_verify" "verify after driver install"

    # ======== FW升降级测试: 3次 ========

    # Test 1: Old(50520011) -> New(00020011)
    log_h1 "TEST 1/3: Upgrade 50520011 -> 00020011"
    do_test_round "$RESULT_DIR/test_01_upgrade_old2new" "$FW_DIR/RP1000P2SFP_20011.img"

    # Test 2: New(00020011) -> Old(50520011)
    log_h1 "TEST 2/3: Downgrade 00020011 -> 50520011"
    do_test_round "$RESULT_DIR/test_02_downgrade_new2old" "$FW_DIR/RP1000P2SFP_50520011.img"

    # Test 3: Old(50520011) -> New(00020011)
    log_h1 "TEST 3/3: Upgrade 50520011 -> 00020011"
    do_test_round "$RESULT_DIR/test_03_upgrade_old2new" "$FW_DIR/RP1000P2SFP_20011.img"

    # ======== Driver Uninstall (item 10) ========
    do_driver_uninstall "$RESULT_DIR/driver_uninstall"
    do_verify "$RESULT_DIR/driver_uninstall_verify" "verify after driver uninstall"

    # ======== Final ========
    do_verify "$RESULT_DIR/99_final" "final verification"

    run_ssh "ls -laR $RESULT_DIR/ > $RESULT_DIR/file_list.txt"

    log_h1 "ALL TESTS COMPLETE"
    log_msg "Results: $RESULT_DIR"
    log_msg "Finished: $(date)"
}

main "$@"
