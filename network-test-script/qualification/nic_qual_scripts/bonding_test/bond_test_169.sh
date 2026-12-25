#!/bin/bash
# NIC Bonding Functional Test Script
# Server: <SERVER_HOST> (Server/Peer side - provides iperf3 server)

RESULT_DIR="/root/bond_test_results"
mkdir -p $RESULT_DIR
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
SUMMARY="$RESULT_DIR/summary_$TIMESTAMP.txt"

log() {
    echo "[$(date +%H:%M:%S)] $*" | tee -a $SUMMARY
}

cleanup_bond() {
    local bond=$1
    log "Cleaning up bond $bond..."
    nmcli con down bond-$bond 2>/dev/null
    nmcli con down bond-slave-${bond}-0 2>/dev/null
    nmcli con down bond-slave-${bond}-1 2>/dev/null
    nmcli con delete bond-$bond 2>/dev/null
    nmcli con delete bond-slave-${bond}-0 2>/dev/null
    nmcli con delete bond-slave-${bond}-1 2>/dev/null
    ip link del $bond 2>/dev/null
    sleep 2
}

setup_bond_and_server() {
    local bond_name=$1
    local mode=$2
    local mode_desc=$3
    local slave0=$4
    local slave1=$5
    local local_ip=$6
    
    log ""
    log "============================================================"
    log "SETUP: $mode_desc (mode=$mode) - [$slave0 + $slave1]"
    log "Bond: $bond_name | IP: $local_ip"
    log "============================================================"

    cleanup_bond $bond_name
    nmcli con down $slave0 2>/dev/null
    nmcli con down $slave1 2>/dev/null
    sleep 1

    # Create bond
    log "Creating bond $bond_name mode=$mode..."
    nmcli con add type bond ifname $bond_name mode $mode miimon 100 2>&1
    if [ $? -ne 0 ]; then
        log "FAIL: Failed to create bond"
        return 1
    fi

    # Add slaves
    nmcli con add type ethernet ifname $slave0 master $bond_name 2>&1
    nmcli con add type ethernet ifname $slave1 master $bond_name 2>&1

    # Configure IP
    nmcli con mod bond-$bond_name ipv4.addresses $local_ip/24 ipv4.method manual ipv4.never-default yes 2>&1

    # Bring up
    log "Bringing up bond $bond_name..."
    nmcli con up bond-$bond_name 2>&1
    sleep 2

    if ! ip link show $bond_name | grep -q "UP"; then
        log "FAIL: Bond interface is not UP"
        return 1
    fi
    log "Bond $bond_name is UP"

    # Show bond info
    cat /proc/net/bonding/$bond_name 2>/dev/null
    
    # Kill any existing iperf3 servers
    pkill iperf3 2>/dev/null
    sleep 1
    
    # Start iperf3 server in background
    log "Starting iperf3 server..."
    nohup iperf3 -s > /dev/null 2>&1 &
    sleep 2
    if pgrep iperf3 > /dev/null; then
        log "iperf3 server started (PID: $(pgrep iperf3))"
    else
        log "WARNING: iperf3 server may not have started"
    fi
    
    return 0
}

teardown_bond() {
    local bond_name=$1
    local slave0=$2
    local slave1=$3
    pkill iperf3 2>/dev/null
    cleanup_bond $bond_name
    nmcli con up $slave0 2>/dev/null
    nmcli con up $slave1 2>/dev/null
    sleep 1
}

# =============================================================
# PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1) - 6 modes
# =============================================================
log "========== PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1) =========="

for mode_info in "0:balance-rr" "1:active-backup" "2:balance-xor" "4:802.3ad" "5:balance-tlb" "6:balance-alb"; do
    mode_num=${mode_info%%:*}
    mode_name=${mode_info##*:}
    setup_bond_and_server "bond6" "$mode_num" "Same-NIC $mode_name" "ens6f0" "ens6f1" "10.99.1.169"
    sleep 85
    teardown_bond "bond6" "ens6f0" "ens6f1"
    sleep 3
done

# =============================================================
# PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0) - 3 modes
# =============================================================
log ""
log "========== PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0) =========="

for mode_info in "0:balance-rr" "1:active-backup" "4:802.3ad"; do
    mode_num=${mode_info%%:*}
    mode_name=${mode_info##*:}
    setup_bond_and_server "bond56" "$mode_num" "Cross-NIC $mode_name" "ens5f0" "ens6f0" "10.99.2.169"
    sleep 85
    teardown_bond "bond56" "ens5f0" "ens6f0"
    sleep 3
done

log ""
log "========== BONDING TEST COMPLETED =========="
log "All results saved to $RESULT_DIR"
