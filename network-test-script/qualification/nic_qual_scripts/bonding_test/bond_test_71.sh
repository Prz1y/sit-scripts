#!/bin/bash
# NIC Bonding Functional Test Script
# Server: <CLIENT_HOST> (Client side)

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

test_bond_mode() {
    local bond_name=$1
    local mode=$2
    local mode_desc=$3
    local slave0=$4
    local slave1=$5
    local local_ip=$6
    local remote_ip=$7
    
    log ""
    log "============================================================"
    log "TEST: $mode_desc (mode=$mode) - [$slave0 + $slave1]"
    log "Bond: $bond_name | Local IP: $local_ip | Remote IP: $remote_ip"
    log "============================================================"

    # Cleanup any previous bond
    cleanup_bond $bond_name
    nmcli con down $slave0 2>/dev/null
    nmcli con down $slave1 2>/dev/null
    sleep 1

    # Create bond
    log "Creating bond $bond_name mode=$mode..."
    nmcli con add type bond ifname $bond_name mode $mode miimon 100 2>&1 | tee -a $SUMMARY
    if [ $? -ne 0 ]; then
        log "RESULT: FAIL - Failed to create bond"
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

    # Verify bond is up
    if ! ip link show $bond_name | grep -q "UP"; then
        log "RESULT: FAIL - Bond interface is not UP"
        cleanup_bond $bond_name
        return 1
    fi
    log "Bond interface $bond_name is UP"

    # Show bond info
    log "Bond info:"
    cat /proc/net/bonding/$bond_name 2>/dev/null | tee -a $SUMMARY

    # Ping test (100 packets)
    log "Ping test: $local_ip -> $remote_ip (100 packets)..."
    ping -c 100 -i 0.2 -W 1 $remote_ip > $RESULT_DIR/ping_${bond_name}_mode${mode}_$TIMESTAMP.txt 2>&1
    local ping_loss
    ping_loss=$(tail -5 $RESULT_DIR/ping_${bond_name}_mode${mode}_$TIMESTAMP.txt | grep -oP '[0-9]+(?=% packet loss)' || echo "N/A")
    local ping_avg
    ping_avg=$(tail -1 $RESULT_DIR/ping_${bond_name}_mode${mode}_$TIMESTAMP.txt | grep -oP '[0-9.]+/[0-9.]+/[0-9.]+/[0-9.]+' || echo "N/A")
    
    log "Ping result: loss=${ping_loss}%, rtt=${ping_avg}"
    if [ "$ping_loss" = "0" ]; then
        log "RESULT: PASS - Ping 100 packets, 0% loss"
    elif [ "$ping_loss" = "N/A" ]; then
        log "RESULT: WARN - Could not parse ping result"
    else
        log "RESULT: FAIL - Ping loss=${ping_loss}%"
    fi

    # iperf3 test
    log "Waiting for remote iperf3 server..."
    sleep 3
    
    log "iperf3 test: $local_ip -> $remote_ip (10s, 4 streams)..."
    iperf3 -c $remote_ip -t 10 -P 4 > $RESULT_DIR/iperf_${bond_name}_mode${mode}_$TIMESTAMP.txt 2>&1
    local iperf_rc=$?
    if [ $iperf_rc -ne 0 ]; then
        log "RESULT: iperf3 test FAILED (exit=$iperf_rc)"
    else
        local bw
        bw=$(grep "sender" $RESULT_DIR/iperf_${bond_name}_mode${mode}_$TIMESTAMP.txt | tail -1 | grep -oP '[0-9.]+ [GM]bits/sec' || echo "N/A")
        log "RESULT: iperf3 bandwidth = $bw"
    fi

    # Cleanup
    cleanup_bond $bond_name
    nmcli con up $slave0 2>/dev/null
    nmcli con up $slave1 2>/dev/null
    sleep 1
    
    log "Test $mode_desc completed."
}

# =============================================================
# PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1)
# =============================================================
log "========== PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1) =========="

for mode_info in "0:balance-rr" "1:active-backup" "2:balance-xor" "4:802.3ad" "5:balance-tlb" "6:balance-alb"; do
    mode_num=${mode_info%%:*}
    mode_name=${mode_info##*:}
    test_bond_mode "bond6" "$mode_num" "Same-NIC $mode_name" "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169"
    sleep 3
done

# =============================================================
# PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0)
# =============================================================
log ""
log "========== PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0) =========="

for mode_info in "0:balance-rr" "1:active-backup" "4:802.3ad"; do
    mode_num=${mode_info%%:*}
    mode_name=${mode_info##*:}
    test_bond_mode "bond56" "$mode_num" "Cross-NIC $mode_name" "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169"
    sleep 3
done

log ""
log "========== BONDING TEST COMPLETED =========="
log "All results saved to $RESULT_DIR"
