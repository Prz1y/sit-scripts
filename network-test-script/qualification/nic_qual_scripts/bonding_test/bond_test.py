#!/usr/bin/env python3
"""
NIC Bonding Functional Test - runs from local WSL controlling both servers.
Uses simple SSH commands, avoids bash quoting issues.
"""
import subprocess
import time
import sys
import os

PASS = os.environ["SSHPASS"]
CLIENT_HOST = os.environ.get("CLIENT_HOST", "192.168.1.10")
PEER_HOST = os.environ.get("PEER_HOST", "192.168.1.20")
SSH_OPTS = ["-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null"]
WSL = ["wsl", "-d", "Debian", "--"]

OUTDIR = os.environ.get("BOND_OUTDIR", "./bond_test_reports")
TIMESTAMP = time.strftime("%Y%m%d_%H%M%S")
REPORT = os.path.join(OUTDIR, f"test_report_{TIMESTAMP}.txt")

def wsl_cmd(cmd_list):
    """Run command via WSL"""
    full_cmd = WSL + cmd_list
    result = subprocess.run(full_cmd, capture_output=True, text=True, timeout=120)
    return result.stdout, result.stderr, result.returncode

def ssh(host, cmd):
    """Run SSH command on remote host via WSL sshpass"""
    ssh_cmd = ["sshpass", "-p", PASS, "ssh"] + SSH_OPTS + [f"root@{host}", cmd]
    return wsl_cmd(ssh_cmd)

def log(msg):
    """Log to report file and stdout"""
    ts = time.strftime("%H:%M:%S")
    line = f"[{ts}] {msg}"
    print(line)
    with open(REPORT, "a", encoding="utf-8") as f:
        f.write(line + "\n")

def clean_all():
    """Thorough cleanup on both servers"""
    log("Cleaning both servers...")
    for host in [CLIENT_HOST, PEER_HOST]:
        ssh(host,
            "rmmod bonding 2>/dev/null; "
            "modprobe bonding; "
            "ip link del bond6 2>/dev/null; "
            "ip link del bond56 2>/dev/null; "
            "pkill -9 iperf3 2>/dev/null; "
            "ip link set ens5f0 down 2>/dev/null; "
            "ip link set ens5f1 down 2>/dev/null; "
            "ip link set ens6f0 down 2>/dev/null; "
            "ip link set ens6f1 down 2>/dev/null; "
            "sleep 1; "
            "ip link set ens5f0 up 2>/dev/null; "
            "ip link set ens5f1 up 2>/dev/null; "
            "ip link set ens6f0 up 2>/dev/null; "
            "ip link set ens6f1 up 2>/dev/null")
    time.sleep(3)

def test_mode(bond, mode, desc, s0, s1, ip71, ip169, label):
    """Test one bonding mode"""
    log("")
    log("=" * 60)
    log(f"TEST: {label} - {desc} (mode={mode})")
    log(f"Slaves: {s0}+{s1} | IPs: {ip71} <-> {ip169}")
    log("=" * 60)

    # ---- STEP 1: Setup 169 ----
    log(f"[169] Creating bond {bond} mode={mode}...")
    cmd_169 = (
        f"ip link add {bond} type bond mode {mode} miimon 100 2>/dev/null; "
        f"ip link set {s0} down; ip link set {s1} down; "
        f"ip link set {s0} master {bond}; ip link set {s1} master {bond}; "
        f"ip addr flush dev {bond} 2>/dev/null; "
        f"ip addr add {ip169}/24 dev {bond}; "
        f"ip link set {bond} up; "
        f"sleep 3; "
        f"ip addr show {bond} | grep -q UP && echo BOND169_READY || echo BOND169_FAIL"
    )
    out, err, rc = ssh(PEER_HOST, cmd_169)
    log(f"  [169] {out.strip()}")

    if "BOND169_FAIL" in out or "BOND169_READY" not in out:
        log(f"  RESULT: FAIL - 169 bond setup failed")
        return

    # Start iperf3 on 169
    ssh(PEER_HOST, "pkill -9 iperf3 2>/dev/null; sleep 1; iperf3 -s -D 2>/dev/null; sleep 1")
    out, _, _ = ssh(PEER_HOST, "pgrep iperf3 && echo IPERF_OK || echo IPERF_FAIL")
    log(f"  [169] iperf3 server: {out.strip()}")

    # ---- STEP 2: Setup 71 ----
    log(f"[71] Creating bond {bond} mode={mode}...")
    cmd_71 = (
        f"ip link add {bond} type bond mode {mode} miimon 100 2>/dev/null; "
        f"ip link set {s0} down; ip link set {s1} down; "
        f"ip link set {s0} master {bond}; ip link set {s1} master {bond}; "
        f"ip addr flush dev {bond} 2>/dev/null; "
        f"ip addr add {ip71}/24 dev {bond}; "
        f"ip link set {bond} up; "
        f"sleep 3; "
        f"ip addr show {bond} | grep -q UP && echo BOND71_READY || echo BOND71_FAIL"
    )
    out, err, rc = ssh(CLIENT_HOST, cmd_71)
    log(f"  [71] {out.strip()}")

    if "BOND71_FAIL" in out or "BOND71_READY" not in out:
        log(f"  RESULT: FAIL - 71 bond setup failed")
        return

    # Bond info
    out, _, _ = ssh(CLIENT_HOST, f"cat /proc/net/bonding/{bond} 2>/dev/null")
    log(f"  Bond info:\n{out}")

    # ---- STEP 3: Ping Test ----
    log(f"  Ping test: 100 packets 10.99.1.71 -> {ip169}...")
    out, _, _ = ssh(CLIENT_HOST, f"ping -c 100 -i 0.2 -W 1 {ip169}")
    # Parse ping result
    for line in out.split("\n"):
        if "packet loss" in line:
            log(f"  Ping: {line.strip()}")
        if "rtt min/avg" in line:
            log(f"  Ping RTT: {line.strip()}")

    if " 0% packet loss" in out:
        log(f"  RESULT: PASS - Ping 100 packets, 0% loss")
    else:
        # Try to find loss percentage
        for line in out.split("\n"):
            if "packet loss" in line:
                import re
                m = re.search(r'(\d+)% packet loss', line)
                if m:
                    loss = m.group(1)
                    log(f"  RESULT: FAIL - Ping loss={loss}%")
                    break
        else:
            log(f"  RESULT: FAIL - Ping unreachable")

    # ---- STEP 4: iperf3 Test ----
    log(f"  iperf3 test: 10s, 4 streams...")
    out, _, _ = ssh(CLIENT_HOST, f"iperf3 -c {ip169} -t 10 -P 4 2>&1")
    for line in out.split("\n"):
        if "sender" in line and "bits/sec" in line:
            log(f"  iperf3: {line.strip()}")
    if "receiver" in out and "bits/sec" in out:
        log(f"  RESULT: iperf3 test completed")
    elif "Connection refused" in out or "No route" in out:
        log(f"  RESULT: FAIL - iperf3 connection failed")
    else:
        log(f"  RESULT: iperf3 test completed")

    # ---- STEP 5: Cleanup ----
    log(f"  Cleaning up...")
    for host in [CLIENT_HOST, PEER_HOST]:
        ssh(host,
            f"ip link del {bond} 2>/dev/null; "
            f"pkill -9 iperf3 2>/dev/null; "
            f"ip link set {s0} up 2>/dev/null; "
            f"ip link set {s1} up 2>/dev/null")
    time.sleep(2)

# ============== MAIN ==============
log("NIC Bonding Functional Test Report")
log("=" * 60)
log(f"Test Time: {time.strftime('%Y-%m-%d %H:%M:%S')}")
log("Server 71: {CLIENT_HOST}")
log("Server 169: {PEER_HOST}")
log("NIC Model: Wangxun RP1000 10GbE SFP+")

# Initial cleanup
clean_all()

# PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1)
log("")
log("#" * 60)
log("PHASE 1: Same-NIC Bonding (ens6f0 + ens6f1)")
log("#" * 60)

test_mode("bond6", 0, "balance-rr",    "ens6f0", "ens6f1", "10.99.1.71", "10.99.1.169", "Same-NIC")
test_mode("bond6", 1, "active-backup", "ens6f0", "ens6f1", "10.99.1.71", "10.99.1.169", "Same-NIC")
test_mode("bond6", 2, "balance-xor",   "ens6f0", "ens6f1", "10.99.1.71", "10.99.1.169", "Same-NIC")
test_mode("bond6", 4, "802.3ad",       "ens6f0", "ens6f1", "10.99.1.71", "10.99.1.169", "Same-NIC")
test_mode("bond6", 5, "balance-tlb",   "ens6f0", "ens6f1", "10.99.1.71", "10.99.1.169", "Same-NIC")
test_mode("bond6", 6, "balance-alb",   "ens6f0", "ens6f1", "10.99.1.71", "10.99.1.169", "Same-NIC")

# PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0)
log("")
log("#" * 60)
log("PHASE 2: Cross-NIC Bonding (ens5f0 + ens6f0)")
log("#" * 60)

test_mode("bond56", 0, "balance-rr",    "ens5f0", "ens6f0", "10.99.2.71", "10.99.2.169", "Cross-NIC")
test_mode("bond56", 1, "active-backup", "ens5f0", "ens6f0", "10.99.2.71", "10.99.2.169", "Cross-NIC")
test_mode("bond56", 4, "802.3ad",       "ens5f0", "ens6f0", "10.99.2.71", "10.99.2.169", "Cross-NIC")

# Final cleanup
clean_all()

log("")
log("#" * 60)
log("ALL TESTS COMPLETED")
log(f"Report saved to: {REPORT}")
log("#" * 60)
