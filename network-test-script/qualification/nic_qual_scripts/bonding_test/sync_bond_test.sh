#!/bin/bash
# Synchronized NIC Bonding Functional Test
# Runs from WSL, controls both ${CLIENT_HOST:-192.168.1.10} and ${PEER_HOST:-192.168.1.20}

PASS="${SSHPASS:?Set SSHPASS env var}"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
SSH71="sshpass -p $PASS ssh $SSH_OPTS root@${CLIENT_HOST:-192.168.1.10}"
SSH169="sshpass -p $PASS ssh $SSH_OPTS root@${PEER_HOST:-192.168.1.20}"

OUTDIR="${OUTDIR:-./bond_test_reports}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
REPORT="$OUTDIR/test_report_$TIMESTAMP.txt"

RESULT_DIR_71="/root/bond_test_results_sync"
RESULT_DIR_169="/root/bond_test_results_sync"

log() {
    echo "[$(date +%H:%M:%S)] $*" | tee -a "$REPORT"
}

# Cleanup any leftover bonds/interfaces on both servers
cleanup_all() {
    log "Cleaning up both servers..."
    $SSH71 "nmcli con delete bond-bond6 bond-bond56 bond-slave-ens6f0 bond-slave-ens6f1 bond-slave-ens5f0 bond-slave-ens6f0 2>/dev/null; ip link del bond6 2>/dev/null; ip link del bond56 2>/dev/null; pkill iperf3 2>/dev/null; nmcli con up ens5f0 2>/dev/null; nmcli con up ens5f1 2>/dev/null; nmcli con up ens6f0 2>/dev/null; nmcli con up ens6f1 2>/dev/null; echo done"
    $SSH169 "nmcli con delete bond-bond6 bond-bond56 bond-slave-ens6f0 bond-slave-ens6f1 bond-slave-ens5f0 bond-slave-ens6f0 2>/dev/null; ip link del bond6 2>/dev/null; ip link del bond56 2>/dev/null; pkill iperf3 2>/dev/null; nmcli con up ens5f0 2>/dev/null; nmcli con up ens5f1 2>/dev/null; nmcli con up ens6f0 2>/dev/null; nmcli con up ens6f1 2>/dev/null; echo done"
    sleep 2
}

# Setup 169: create bond + start iperf3 server
setup_169() {
    local bond=$1 mode=$2 slave0=$3 slave1=$4 ip=$5
    log "  [169] Setting up bond $bond mode=$mode ($slave0 + $slave1) IP=$ip"
    
    $SSH169 "
        nmcli con down $slave0 2>/dev/null
        nmcli con down $slave1 2>/dev/null
        sleep 1
        nmcli con add type bond ifname $bond mode $mode miimon 100 2>&1
        nmcli con add type ethernet ifname $slave0 master $bond 2>&1
        nmcli con add type ethernet ifname $slave1 master $bond 2>&1
        nmcli con mod bond-$bond ipv4.addresses $ip/24 ipv4.method manual ipv4.never-default yes 2>&1
        nmcli con up bond-$bond 2>&1
        sleep 2
        if ip link show $bond | grep -q UP; then
            pkill iperf3 2>/dev/null
            sleep 1
            nohup iperf3 -s > /dev/null 2>&1 &
            sleep 1
            echo 'BOND_READY'
        else
            echo 'BOND_FAIL'
        fi
    "
}

# Setup 71: create bond + run tests
test_71() {
    local bond=$1 mode=$2 slave0=$3 slave1=$4 local_ip=$5 remote_ip=$6 label=$7
    
    log "  [71] Testing bond $bond mode=$mode ($slave0 + $slave1) $local_ip -> $remote_ip"
    
    local result
    result=$($SSH71 "
        nmcli con down $slave0 2>/dev/null
        nmcli con down $slave1 2>/dev/null
        sleep 1
        nmcli con add type bond ifname $bond mode $mode miimon 100 2>&1 || { echo 'CREATE_FAIL'; exit 1; }
        nmcli con add type ethernet ifname $slave0 master $bond 2>&1
        nmcli con add type ethernet ifname $slave1 master $bond 2>&1
        nmcli con mod bond-$bond ipv4.addresses $local_ip/24 ipv4.method manual ipv4.never-default yes 2>&1
        nmcli con up bond-$bond 2>&1
        sleep 3
        
        if ! ip link show $bond | grep -q UP; then
            echo 'BOND_UP_FAIL'
            exit 1
        fi
        
        # Show bond info
        echo '=== BOND_INFO ==='
        cat /proc/net/bonding/$bond 2>/dev/null
        echo '=== END_BOND_INFO ==='
        
        # Ping test
        echo '=== PING_START ==='
        ping -c 100 -i 0.2 -W 1 $remote_ip 2>&1
        PING_RC=\$?
        echo '=== PING_END ==='
        
        # Small delay
        sleep 2
        
        # iperf3 test
        echo '=== IPERF_START ==='
        iperf3 -c $remote_ip -t 10 -P 4 2>&1
        IPERF_RC=\$?
        echo '=== IPERF_END ==='
        
        echo \"PING_EXIT=\$PING_RC\"
        echo \"IPERF_EXIT=\$IPERF_RC\"
    " 2>&1)
    
    echo "$result" >> "$REPORT"
    
    # Parse ping result
    local ping_loss
    ping_loss=$(echo "$result" | sed -n '/PING_START/,/PING_END/p' | grep -oP '[0-9]+(?=% packet loss)' || echo "N/A")
    local ping_rtt
    ping_rtt=$(echo "$result" | grep -oP 'rtt min/avg/max/mdev = \K[0-9./]+' || echo "N/A")
    
    # Parse iperf result
    local iperf_bw
    iperf_bw=$(echo "$result" | sed -n '/IPERF_START/,/IPERF_END/p' | grep "sender" | tail -1 | grep -oP '[0-9.]+ [GM]bits/sec' || echo "N/A")
    
    # Judge result
    if [ "$ping_loss" = "0" ]; then
        log "  RESULT: PASS - $label mode=$mode | ping: 0% loss, rtt=$ping_rtt | iperf3: $iperf_bw"
    elif [ "$ping_loss" = "N/A" ]; then
        log "  RESULT: FAIL - $label mode=$mode | ping parsing failed | iperf3: $iperf_bw"
    else
        log "  RESULT: FAIL - $label mode=$mode | ping loss=$ping_loss%, rtt=$ping_rtt | iperf3: $iperf_bw"
    fi
}

# Teardown both servers
teardown_both() {
    local bond=$1 slave0=$2 slave1=$3
    log "  Teardown bond $bond..."
    $SSH71 "nmcli con down bond-$bond 2>/dev/null; nmcli con delete bond-$bond bond-slave-${slave0} bond-slave-${slave1} 2>/dev/null; ip link del $bond 2>/dev/null; nmcli con up $slave0 2>/dev/null; nmcli con up $slave1 2>/dev/null" 2>/dev/null
    $SSH169 "nmcli con down bond-$bond 2>/dev/null; nmcli con delete bond-$bond bond-slave-${slave0} bond-slave-${slave1} 2>/dev/null; ip link del $bond 2>/dev/null; pkill iperf3 2>/dev/null; nmcli con up $slave0 2>/dev/null; nmcli con up $slave1 2>/dev/null" 2>/dev/null
    sleep 2
}

run_bond_test() {
    local bond=$1 mode=$2 mode_desc=$3 slave0=$4 slave1=$5 ip71=$6 ip169=$7 label=$8
    
    log ""
    log "============================================================"
    log "TEST: $label - $mode_desc (mode=$mode)"
    log "Bond: $bond | Slaves: $slave0 + $slave1"
    log "71: $ip71  <->  169: $ip169"
    log "============================================================"
    
    # Setup 169 first
    local setup_result
    setup_result=$(setup_169 "$bond" "$mode" "$slave0" "$slave1" "$ip169")
    log "  [169] Setup result: $setup_result"
    
    if echo "$setup_result" | grep -q "BOND_FAIL"; then
        log "  RESULT: FAIL - 169 bond setup failed"
        teardown_both "$bond" "$slave0" "$slave1"
        return 1
    fi
    
    # Test on 71
    test_71 "$bond" "$mode" "$slave0" "$slave1" "$ip71" "$ip169" "$label"
    
    # Teardown
    teardown_both "$bond" "$slave0" "$slave1"
}

# ============================================
# MAIN
# ============================================
log "NIC Bonding Functional Test Report"
log "================================="
log "Test Time: $(date)"
log "Server 71: ${CLIENT_HOST:-192.168.1.10} (Prz1y-tungsten)"
log "Server 169: ${PEER_HOST:-192.168.1.20} (Prz1y-tungsten)"
log "NIC Model: 网讯 RP1000 10GbE SFP+"

# Initial cleanup
cleanup_all

# PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1) - All 6 modes
log ""
log "########## PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1) ##########"

run_bond_test "bond6" "0" "balance-rr"      "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
run_bond_test "bond6" "1" "active-backup"   "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
run_bond_test "bond6" "2" "balance-xor"     "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
run_bond_test "bond6" "4" "802.3ad"         "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
run_bond_test "bond6" "5" "balance-tlb"     "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
run_bond_test "bond6" "6" "balance-alb"     "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"

# PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0) - Key 3 modes
log ""
log "########## PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0) ##########"

run_bond_test "bond56" "0" "balance-rr"     "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169" "Cross-NIC"
run_bond_test "bond56" "1" "active-backup"  "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169" "Cross-NIC"
run_bond_test "bond56" "4" "802.3ad"        "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169" "Cross-NIC"

# Final cleanup
cleanup_all

log ""
log "########## ALL BONDING TESTS COMPLETED ##########"
log "Report: $REPORT"
log "================================================"

# Generate summary
echo "" >> "$REPORT"
echo "========================================" >> "$REPORT"
echo "TEST SUMMARY" >> "$REPORT"
echo "========================================" >> "$REPORT"
grep "RESULT:" "$REPORT" >> "$REPORT"
