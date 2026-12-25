#!/bin/bash
# Bonding test - runs on ${CLIENT_HOST:-192.168.1.10}, SSH to 169 for coordination
# Usage: bash run_on_71.sh

PASS="${SSHPASS:?Set SSHPASS env var}"
SSH169="sshpass -p $PASS ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@${PEER_HOST:-192.168.1.20}"
LOG="/root/bond_test_final.log"
> $LOG

log() { echo "[$(date +%H:%M:%S)] $*" | tee -a $LOG; }

# Clean single bond on both sides
clean_bond() {
    local bond=$1 s0=$2 s1=$3
    ip link del $bond 2>/dev/null
    nmcli con delete bond-$bond bond-slave-${s0} bond-slave-${s1} 2>/dev/null
    $SSH169 "ip link del $bond 2>/dev/null; nmcli con delete bond-$bond bond-slave-${s0} bond-slave-${s1} 2>/dev/null; pkill -9 iperf3 2>/dev/null"
    nmcli con up $s0 2>/dev/null
    nmcli con up $s1 2>/dev/null
    $SSH169 "nmcli con up $s0 2>/dev/null; nmcli con up $s1 2>/dev/null"
    sleep 2
}

# Test one bond mode
test_mode() {
    local bond=$1 mode=$2 desc=$3 s0=$4 s1=$5 ip71=$6 ip169=$7 label=$8
    
    log ""
    log "============================================================"
    log "TEST: $label - $desc (mode=$mode)"
    log "Slaves: $s0 + $s1 | IP: $ip71 <-> $ip169"
    log "============================================================"
    
    # Clean first
    clean_bond $bond $s0 $s1
    
    # ---- Setup 169 ----
    log "[169] Creating bond $bond mode=$mode..."
    $SSH169 "
nmcli con down $s0 2>/dev/null
nmcli con down $s1 2>/dev/null
sleep 1
nmcli con add type bond ifname $bond mode $mode miimon 100
nmcli con add type ethernet ifname $s0 master $bond
nmcli con add type ethernet ifname $s1 master $bond
nmcli con mod bond-$bond ipv4.addresses $ip169/24 ipv4.method manual
nmcli con up bond-$bond
sleep 3
ip -br addr show $bond | grep UP && echo '169_BOND_READY' || echo '169_BOND_FAIL'
" 2>&1 | tee -a $LOG
    
    if ! grep -q "169_BOND_READY" $LOG; then
        log "RESULT: FAIL - 169 bond setup failed"
        return 1
    fi
    
    # ---- Setup 71 ----
    log "[71] Creating bond $bond mode=$mode..."
    nmcli con down $s0 2>/dev/null
    nmcli con down $s1 2>/dev/null
    sleep 1
    nmcli con add type bond ifname $bond mode $mode miimon 100
    nmcli con add type ethernet ifname $s0 master $bond
    nmcli con add type ethernet ifname $s1 master $bond
    nmcli con mod bond-$bond ipv4.addresses $ip71/24 ipv4.method manual
    nmcli con up bond-$bond
    sleep 3
    
    if ! ip link show $bond | grep -q UP; then
        log "RESULT: FAIL - 71 bond not UP"
        return 1
    fi
    log "[71] Bond is UP"
    
    # Show bond info
    cat /proc/net/bonding/$bond 2>/dev/null | tee -a $LOG
    
    # Start iperf3 on 169
    $SSH169 "pkill -9 iperf3 2>/dev/null; sleep 1; iperf3 -s -D; sleep 1; pgrep iperf3 && echo IPERF_READY" 2>&1 | tee -a $LOG
    
    # ---- Ping Test ----
    log "Ping test: 100 packets..."
    ping -c 100 -i 0.2 -W 1 $ip169 2>&1 | tee -a $LOG
    PING_LOSS=$(tail -3 $LOG | grep -oP '[0-9]+(?=% packet loss)' || echo "N/A")
    
    if [ "$PING_LOSS" = "0" ]; then
        log "RESULT: PASS - Ping 100 packets, 0% loss"
    else
        log "RESULT: FAIL - Ping loss=$PING_LOSS%"
    fi
    
    # ---- iperf3 Test ----
    log "iperf3 test: 10s, 4 streams..."
    iperf3 -c $ip169 -t 10 -P 4 2>&1 | tee -a $LOG
    IPERF_BW=$(grep "sender" $LOG | tail -1 | grep -oP '[0-9.]+ [GM]bits/sec' || echo "N/A")
    log "RESULT: iperf3 bandwidth = $IPERF_BW"
    
    # ---- Cleanup ----
    clean_bond $bond $s0 $s1
    log "Test $label $desc completed."
}

# ========== MAIN ==========
log "NIC Bonding Functional Test - $(date)"
log "Server: ${CLIENT_HOST:-192.168.1.10} -> ${PEER_HOST:-192.168.1.20}"

# Initial full cleanup
log "Initial cleanup..."
ip link del bond6 2>/dev/null; ip link del bond56 2>/dev/null
nmcli con delete bond-bond6 bond-slave-ens5f0 bond-slave-ens5f1 bond-slave-ens6f0 bond-slave-ens6f1 2>/dev/null
$SSH169 "pkill -9 iperf3 2>/dev/null; ip link del bond6 2>/dev/null; ip link del bond56 2>/dev/null; nmcli con delete bond-bond6 bond-slave-ens5f0 bond-slave-ens5f1 bond-slave-ens6f0 bond-slave-ens6f1 2>/dev/null"
nmcli con up ens5f0 2>/dev/null; nmcli con up ens5f1 2>/dev/null; nmcli con up ens6f0 2>/dev/null; nmcli con up ens6f1 2>/dev/null
$SSH169 "nmcli con up ens5f0 2>/dev/null; nmcli con up ens5f1 2>/dev/null; nmcli con up ens6f0 2>/dev/null; nmcli con up ens6f1 2>/dev/null"
sleep 3

# Phase 1: Same-NIC (ens6f0 + ens6f1) - All 6 modes
log ""
log "########## PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1) ##########"

test_mode "bond6" "0" "balance-rr"    "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
test_mode "bond6" "1" "active-backup" "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
test_mode "bond6" "2" "balance-xor"   "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
test_mode "bond6" "4" "802.3ad"       "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
test_mode "bond6" "5" "balance-tlb"   "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"
test_mode "bond6" "6" "balance-alb"   "ens6f0" "ens6f1" "10.99.1.71" "10.99.1.169" "Same-NIC"

# Phase 2: Cross-NIC (ens5f0 + ens6f0) - 3 key modes
log ""
log "########## PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0) ##########"

test_mode "bond56" "0" "balance-rr"    "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169" "Cross-NIC"
test_mode "bond56" "1" "active-backup" "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169" "Cross-NIC"
test_mode "bond56" "4" "802.3ad"       "ens5f0" "ens6f0" "10.99.2.71" "10.99.2.169" "Cross-NIC"

log ""
log "########## ALL TESTS COMPLETED ##########"
grep "RESULT:" $LOG
