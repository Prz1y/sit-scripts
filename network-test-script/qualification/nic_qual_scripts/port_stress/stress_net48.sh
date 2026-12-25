#!/bin/bash
#=======================================================================
# stress_net48.sh - Physical 10G NIC stress test: iperf traffic for 48h
#
# Test criteria:
#   1. System stays healthy: no errors in system log (journalctl/dmesg)
#      or BMC SEL log (ipmitool) during the whole run
#   2. No packet loss on any port; bandwidth reaches the performance
#      standard (BW_THRESHOLD_G, default 9.0 Gbit/s for a 10G port)
#   3. Same-business NICs are stressed simultaneously (all 12 clients
#      are started together)
#
# Topology (project convention, see redo_71.sh / redo_169.sh):
#   Servers: 71 (<CLIENT_HOST>) and 169 (<SERVER_HOST>)
#   Ports  : ens1f0..ens6f1 (12 ports per server)
#   IPs    : one /24 subnet per port pair, SUBNET = N*10+F
#              71  side: 192.168.<SUBNET>.71
#              169 side: 192.168.<SUBNET>.169
#
# Usage (run as root on the servers):
#   On 169:  bash stress_net48.sh server     # IPs + iperf servers + sar + monitor
#   On 71 :  bash stress_net48.sh client     # IPs + precheck + 12x48h clients + sar + monitor
#   Either:  bash stress_net48.sh check      # one health snapshot
#            bash stress_net48.sh status     # quick status
#   On 71 :  bash stress_net48.sh report     # final PASS/FAIL report
#   Either:  bash stress_net48.sh stop       # stop test + collectors
#
# Requirement mapping:
#   server : iperf -s                                   -> server mode
#            (one iperf3 instance bound per port IP; a single classic
#             iperf instance when iperf3 is not installed)
#   client : iperf -c <dst> -w 512k -i 2 -t 172800      -> client mode
#            (-B <src> added so traffic of each port uses that port,
#             otherwise everything would go via the default route)
#   bandwidth log: nohup sar -n DEV 2 >> ...log          -> sar collectors
#            (DEV for bandwidth, EDEV for drops, -u for system health)
#
# Notes:
#   - iperf3 is preferred if installed (project env uses iperf3); falls
#     back to classic iperf. Both honor -w/-i/-t/-c/-s/-B/-p.
#   - Set IPERF_FORCE=iperf to force classic iperf v2.
#   - Set SETUP_IPS=0 to skip IP assignment (e.g. after redo_71/redo_169).
#   - About 300MB disk space needed per server for 48h sar logs.
#=======================================================================
set -u

#------------------------------ config ----------------------------------
LOGDIR="/root/stress_net48"
TEST_DURATION=${TEST_DURATION:-172800}   # 48h in seconds (172800); override e.g. TEST_DURATION=60 for a quick perf check
IPERF_WINDOW="512k"             # -w window size (per requirement)
IPERF_INTERVAL=2                # -i report interval seconds (per requirement)
IPERF_PARALLEL=1                # -P streams per client (1 = classic iperf)
SAR_INTERVAL=2                  # sar sampling interval (per requirement)
CHECK_INTERVAL=600              # health snapshot period in monitor mode
BW_THRESHOLD_G=9.0              # pass standard for a 10G port (Gbit/s)
PING_COUNT=5                    # ICMP probes per port per snapshot
SETUP_IPS=1                     # 1 = assign test-port IPs if missing
BMC_IP=""                       # e.g. "<SERVER_HOST>"; empty = local SEL
BMC_USER="admin"
BMC_PASS="${BMC_PASS:-}"
IPERF_FORCE=""                  # "iperf3" | "iperf" | empty = auto-detect
#-----------------------------------------------------------------------

SELF=$(readlink -f "$0")
LOG_ERROR_PAT='error|fail|fault|oops|panic|call trace|link is down|link down|link reset|timeout|txgbe|ixgbe|fatal'
LOG_EXCLUDE_PAT='audit:|apparmor|SELinux|IPv6: ADDRCONF|SATA link down|P2A bridge disabled'
SIDE=""
IPERF_BIN=""
IPERF_PORT=""
SYSCTL_RAISED=0                 # 1 = net.core.{w,r}mem_max raised to >= 1MB

#-----------------------------------------------------------------------
# helpers
#-----------------------------------------------------------------------

detect_side() {
    ip -br addr show 2>/dev/null | grep -Eo '192\.168\.[0-9]+\.(71|169)' | head -1 | sed 's/.*\.//'
}

# iperf (classic) first: the test case command is "iperf -c IP -w 512k ...",
# and classic iperf reaches ~9.4G with -w 512k while iperf3 locks cwnd to the
# window size (only ~5.3G). iperf3 is kept as a fallback.
detect_iperf() {
    if [ -n "$IPERF_FORCE" ]; then
        IPERF_BIN=$IPERF_FORCE
    elif command -v iperf >/dev/null 2>&1; then
        IPERF_BIN=iperf
    elif command -v iperf3 >/dev/null 2>&1; then
        IPERF_BIN=iperf3
    else
        echo "ERROR: neither iperf nor iperf3 found" >&2
        exit 1
    fi
    if [ "$IPERF_BIN" = "iperf3" ]; then IPERF_PORT=5201; else IPERF_PORT=5001; fi
    echo "iperf binary: $IPERF_BIN (port $IPERF_PORT)"
}

# prints: iface ip_71 ip_169
ports_list() {
    local n f s
    for n in 1 2 3 4 5 6; do
        for f in 0 1; do
            s=$((n * 10 + f))
            echo "ens${n}f${f} 192.168.${s}.71 192.168.${s}.169"
        done
    done
}

init_dirs() {
    mkdir -p "$LOGDIR/iperf" "$LOGDIR/sar" "$LOGDIR/check"
}

start_ts() {
    [ -f "$LOGDIR/start_ts" ] && cat "$LOGDIR/start_ts" || echo 0
}

elapsed() {
    local st
    st=$(start_ts)
    if [ "$st" -gt 0 ] 2>/dev/null; then echo $(( $(date +%s) - st )); else echo 0; fi
}

# ip -s link err/drop counters: "rxerr rxdrop txerr txdrop"
ipstat() {
    ip -s link show "$1" 2>/dev/null | awk '
        /RX:/ {inrx=1; next}
        inrx  {rxerr=$3; rxdrop=$4; inrx=0; next}
        /TX:/ {intx=1; next}
        intx  {txerr=$3; txdrop=$4; intx=0}
        END   {print rxerr+0, rxdrop+0, txerr+0, txdrop+0}'
}

# assign IP if the port does not have it yet (idempotent)
ensure_ip() {
    local iface=$1 ip=$2
    if ip -br addr show "$iface" 2>/dev/null | grep -q "$ip/"; then
        return 0
    fi
    ip addr flush dev "$iface" 2>/dev/null
    ip addr add "$ip/24" dev "$iface"
    ip link set "$iface" up
}

# iperf3 -w 512k needs SO_SNDBUF/SO_RCVBUF >= 512k; the kernel doubles the
# requested size, so net.core.{w,r}mem_max must be >= 1MB. Default 212992
# (208k) makes iperf3 exit with "socket buffer size not set correctly".
raise_sockbuf() {
    local cur want=1048576
    cur=$(sysctl -n net.core.wmem_max 2>/dev/null)
    if [ "$cur" -lt "$want" ] 2>/dev/null; then
        sysctl -q -w net.core.wmem_max=67108864 net.core.rmem_max=67108864
        echo "raised net.core.{w,r}mem_max $cur -> 67108864 (needed for -w $IPERF_WINDOW)"
        SYSCTL_RAISED=1
    fi
}

# archive previous run evidence, keep per-test logs
archive_prev() {
    [ -d "$LOGDIR" ] || return 0
    local ts
    ts=$(date +%Y%m%d_%H%M%S)
    local f
    for f in sar/sar_dev.log sar/sar_edev.log sar/sar_cpu.log \
             check/check.log check/monitor.log \
             baseline_ip.txt baseline_ethtool.txt start_ts \
             .syslog_marker .bmc_sel_count; do
        [ -s "$LOGDIR/$f" ] && mv "$LOGDIR/$f" "$LOGDIR/$f.$ts"
    done
    if ls "$LOGDIR"/iperf/*.log >/dev/null 2>&1; then
        mkdir -p "$LOGDIR/iperf.$ts"
        mv "$LOGDIR"/iperf/*.log "$LOGDIR/iperf.$ts"/
        echo "previous iperf logs archived to $LOGDIR/iperf.$ts"
    fi
}

start_sar() {
    if ! command -v sar >/dev/null 2>&1; then
        echo "WARN: sar not found (install sysstat). sar bandwidth log skipped."
        return
    fi
    : > "$LOGDIR/sar.pid"
    nohup sar -n DEV 2 >> "$LOGDIR/sar/sar_dev.log" &   echo $! >> "$LOGDIR/sar.pid"
    nohup sar -n EDEV 2 >> "$LOGDIR/sar/sar_edev.log" & echo $! >> "$LOGDIR/sar.pid"
    nohup sar -u 2 >> "$LOGDIR/sar/sar_cpu.log" &       echo $! >> "$LOGDIR/sar.pid"
    sleep 1
    echo "sar collectors started (pid: $(tr '\n' ' ' < "$LOGDIR/sar.pid"))"
}

capture_baseline() {
    local iface ip71 ip169
    : > "$LOGDIR/baseline_ip.txt"
    : > "$LOGDIR/baseline_ethtool.txt"
    while read -r iface ip71 ip169; do
        echo "$iface $(ipstat "$iface")" >> "$LOGDIR/baseline_ip.txt"
        ethtool -S "$iface" 2>/dev/null | awk -F': *' -v i="$iface" '
            $1 ~ /drop|error|miss|overrun|fifo|crc|timeout|discard|tx_aborted|tx_busy/ && $2 != 0 {
                print i, $1, $2}' >> "$LOGDIR/baseline_ethtool.txt"
    done < <(ports_list)
    echo "baseline captured: ip counter lines=$(wc -l < "$LOGDIR/baseline_ip.txt"), non-zero ethtool counters=$(wc -l < "$LOGDIR/baseline_ethtool.txt")"
}

#-----------------------------------------------------------------------
# health checks
#-----------------------------------------------------------------------

check_syslog() {
    echo "  -- system log (journalctl err+ / dmesg) --"
    local marker="$LOGDIR/.syslog_marker" since="" tmp errs n
    [ -f "$marker" ] && since=$(cat "$marker")
    date '+%F %T' > "$marker"
    tmp=$(mktemp)
    if command -v journalctl >/dev/null 2>&1; then
        if [ -n "$since" ]; then
            journalctl --since "$since" -p err --no-pager 2>/dev/null >> "$tmp"
        else
            # first snapshot: use test start time if available, else last hour
            local st
            st=$(start_ts)
            if [ "$st" -gt 0 ] 2>/dev/null; then
                journalctl --since "$(date -d @$st '+%F %T')" -p err --no-pager 2>/dev/null >> "$tmp"
            else
                journalctl --since "-1 hour" -p err --no-pager 2>/dev/null >> "$tmp"
            fi
        fi
    fi
    dmesg -T 2>/dev/null | tail -500 >> "$tmp"
    errs=$(grep -iE "$LOG_ERROR_PAT" "$tmp" 2>/dev/null | grep -ivE "$LOG_EXCLUDE_PAT" | sort -u)
    if [ -n "$errs" ]; then
        n=$(echo "$errs" | wc -l)
        echo "  ALERT: $n system log error line(s) since last check"
        echo "$errs" | head -10 | sed 's/^/    /'
    else
        echo "  OK: no matching system log errors"
    fi
    rm -f "$tmp"
}

check_bmc() {
    echo "  -- BMC SEL (ipmitool) --"
    if ! command -v ipmitool >/dev/null 2>&1; then
        echo "  SKIP: ipmitool not installed, BMC criterion not verified"
        return
    fi
    local sel base cur
    if [ -n "$BMC_IP" ]; then
        sel="ipmitool -I lanplus -H $BMC_IP -U $BMC_USER -P $BMC_PASS sel list"
    else
        sel="ipmitool sel list"
    fi
    base=0
    [ -f "$LOGDIR/.bmc_sel_count" ] && base=$(cat "$LOGDIR/.bmc_sel_count" 2>/dev/null)
    cur=$($sel 2>/dev/null | grep -cE '^[0-9a-fA-F]+ *\|')
    if [ -z "$cur" ]; then
        echo "  WARN: BMC SEL query failed (check BMC_IP config / ipmi driver)"
        cur=$base
    fi
    if [ "$cur" -gt "$base" ]; then
        echo "  ALERT: BMC SEL grew from $base to $cur entries"
        $sel 2>/dev/null | grep -E '^[0-9a-fA-F]+ *\|' | tail -n $((cur - base)) | sed 's/^/    SEL: /'
    else
        echo "  OK: BMC SEL stable ($cur entries)"
    fi
    echo "$cur" > "$LOGDIR/.bmc_sel_count"
}

check_nic_delta() {
    echo "  -- NIC error/drop counters (ip -s link + ethtool -S) --"
    if [ ! -s "$LOGDIR/baseline_ip.txt" ]; then
        echo "  SKIP: baseline not captured yet (run server/client mode first)"
        return
    fi
    local iface ip71 ip169 base brxerr brxdrop btxerr btxdrop rxerr rxdrop txerr txdrop
    local alerts=0
    while read -r iface ip71 ip169; do
        base=$(grep "^$iface " "$LOGDIR/baseline_ip.txt" 2>/dev/null)
        read -r _ brxerr brxdrop btxerr btxdrop <<< "$base"
        read -r rxerr rxdrop txerr txdrop <<< "$(ipstat "$iface")"
        if [ $((rxerr - brxerr)) -gt 0 ] || [ $((rxdrop - brxdrop)) -gt 0 ] || \
           [ $((txerr - btxerr)) -gt 0 ] || [ $((txdrop - btxdrop)) -gt 0 ]; then
            echo "  ALERT: $iface delta rx_err=$((rxerr-brxerr)) rx_drop=$((rxdrop-brxdrop)) tx_err=$((txerr-btxerr)) tx_drop=$((txdrop-btxdrop))"
            alerts=$((alerts+1))
        fi
    done < <(ports_list)
    [ "$alerts" -eq 0 ] && echo "  OK: no ip -s link error/drop counter increase"

    local et_alerts=0 key val basev
    while read -r iface ip71 ip169; do
        while read -r key val; do
            [ -z "$key" ] && continue
            basev=$(awk -v i="$iface" -v k="$key" '$1==i && $2==k {print $3}' "$LOGDIR/baseline_ethtool.txt")
            [ -z "$basev" ] && basev=0
            if [ "$val" -gt "$basev" ]; then
                echo "  ALERT: $iface $key $basev -> $val"
                et_alerts=$((et_alerts+1))
            fi
        done < <(ethtool -S "$iface" 2>/dev/null | awk -F': *' '
            # only real hardware error counters (nic_perf_test.sh logcheck scope);
            # fdir_miss grows naturally under load and is NOT an error
            $1 ~ /rx_crc_errors|rx_missed_errors|tx_timeout_count|rx_fifo_errors|tx_fifo_errors|rx_length_errors|rx_over_errors|rx_errors|tx_errors|tx_aborted_errors|tx_dropped|rx_dropped/ && $2 != 0 {print $1, $2}')
    done < <(ports_list)
    [ "$et_alerts" -eq 0 ] && echo "  OK: no ethtool error/drop counter increase"
}

check_ping() {
    echo "  -- ping loss per port --"
    local iface ip71 ip169 src dst loss nfail=0
    while read -r iface ip71 ip169; do
        if [ "$SIDE" = "71" ]; then src=$ip71; dst=$ip169; else src=$ip169; dst=$ip71; fi
        loss=$(ping -c "$PING_COUNT" -W 1 -I "$src" "$dst" 2>/dev/null | grep -oE '[0-9.]+% packet loss' | head -1 | awk '{print $1}')
        if [ -z "$loss" ]; then
            echo "  ALERT: $iface no ICMP response ($src -> $dst)"
            nfail=$((nfail+1))
        elif [ "${loss%\%}" != "0" ]; then
            echo "  ALERT: $iface $src -> $dst loss ${loss}"
            nfail=$((nfail+1))
        fi
    done < <(ports_list)
    [ "$nfail" -eq 0 ] && echo "  OK: no packet loss (${PING_COUNT}x ping per port)"
}

check_iperf_alive() {
    echo "  -- iperf process check --"
    local n iface ip71 ip169 running
    if [ "$SIDE" = "71" ]; then
        n=$(pgrep -f "$IPERF_BIN -c" 2>/dev/null | wc -l)
        if [ "$n" -lt 12 ]; then
            echo "  ALERT: only $n/12 iperf client(s) running"
            # client cmdlines carry IPs (not iface names): match by -B source IP
            running=$(pgrep -af "$IPERF_BIN -c" 2>/dev/null | grep -oE '192\.168\.[0-9]+\.71' | sort -u)
            while read -r iface ip71 ip169; do
                echo "$running" | grep -q "$ip71" || echo "    missing client: $iface ($ip71)"
            done < <(ports_list)
        else
            echo "  OK: 12 iperf clients running"
        fi
    else
        if [ "$IPERF_BIN" = "iperf3" ]; then
            n=$(pgrep -fc "iperf3 -s" 2>/dev/null)
            if [ "$n" -lt 12 ]; then echo "  ALERT: only $n/12 iperf3 servers"; else echo "  OK: 12 iperf3 servers running"; fi
        else
            n=$(pgrep -fc "iperf -s" 2>/dev/null)
            if [ "$n" -lt 1 ]; then echo "  ALERT: iperf server not running"; else echo "  OK: iperf server running"; fi
        fi
    fi
}

check_snapshot() {
    local ts
    ts=$(date '+%F %T')
    {
        echo "==== CHECK $ts side=${SIDE:-unknown} elapsed=$(elapsed)s ===="
        echo "-- system: $(uptime -p) | load $(cut -d' ' -f1-3 /proc/loadavg) | mem $(free -m | awk '/Mem:/{print $3"/"$2" MB"}')"
        echo "### SECTION syslog"
        check_syslog
        echo "### SECTION bmc"
        check_bmc
        if [ -z "$SIDE" ]; then
            echo "  note: test IPs not detected on this host, NIC/ping/iperf checks skipped"
        else
            echo "### SECTION nic"
            check_nic_delta
            echo "### SECTION ping"
            check_ping
            echo "### SECTION iperf"
            check_iperf_alive
        fi
    } >> "$LOGDIR/check/check.log"
    echo "snapshot appended to $LOGDIR/check/check.log"
}

#-----------------------------------------------------------------------
# modes
#-----------------------------------------------------------------------

cmd_server() {
    detect_iperf
    init_dirs
    archive_prev
    raise_sockbuf
    local iface ip71 ip169
    if [ "$SETUP_IPS" = "1" ]; then
        echo "== ensure port IPs (169 side) =="
        while read -r iface ip71 ip169; do ensure_ip "$iface" "$ip169"; done < <(ports_list)
    fi
    SIDE=$(detect_side)
    [ "$SIDE" != "169" ] && { echo "ERROR: server mode expects to run on 169 (detected: ${SIDE:-none})"; exit 1; }
    echo "$(date +%s)" > "$LOGDIR/start_ts"

    echo "== stopping old iperf processes =="
    pkill -9 -f "iperf3 -s" 2>/dev/null; pkill -9 -f "iperf -s" 2>/dev/null
    sleep 1

    # known pitfall: firewalld blocks the iperf port by default
    if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
        firewall-cmd --permanent --add-port=$IPERF_PORT/tcp >/dev/null 2>&1
        firewall-cmd --reload >/dev/null 2>&1
        echo "firewalld: port $IPERF_PORT/tcp opened"
    fi

    echo "== starting iperf servers =="
    if [ "$IPERF_BIN" = "iperf3" ]; then
        : > "$LOGDIR/server.pid"
        while read -r iface ip71 ip169; do
            nohup iperf3 -s -B "$ip169" -p "$IPERF_PORT" > /dev/null 2>&1 &
            echo $! >> "$LOGDIR/server.pid"
        done < <(ports_list)
        echo "server cmd: iperf3 -s -B 192.168.<subnet>.169 -p $IPERF_PORT  (12 instances)"
    else
        nohup iperf -s -p "$IPERF_PORT" > /dev/null 2>&1 &
        echo $! > "$LOGDIR/server.pid"
        echo "server cmd: iperf -s -p $IPERF_PORT  (single instance handles all ports)"
    fi
    sleep 2
    echo "listening on :$IPERF_PORT: $(ss -lnt 2>/dev/null | grep -c ":$IPERF_PORT")"
    echo "server procs : $(pgrep -fc "$IPERF_BIN -s" 2>/dev/null)"

    start_sar
    capture_baseline
    echo "== starting background health monitor =="
    # invoke via bash: scp-pushed script may lack the +x bit
    nohup bash "$SELF" monitor >> "$LOGDIR/check/monitor.log" 2>&1 &
    echo $! > "$LOGDIR/monitor.pid"
    echo "server side ready. now run client mode on 71."
}

cmd_client() {
    detect_iperf
    init_dirs
    archive_prev
    raise_sockbuf
    local iface ip71 ip169 fail=0 n bad
    if [ "$SETUP_IPS" = "1" ]; then
        echo "== ensure port IPs (71 side) =="
        while read -r iface ip71 ip169; do ensure_ip "$iface" "$ip71"; done < <(ports_list)
    fi
    SIDE=$(detect_side)
    [ "$SIDE" != "71" ] && { echo "ERROR: client mode expects to run on 71 (detected: ${SIDE:-none})"; exit 1; }

    echo "== link precheck (all 12 ports) =="
    while read -r iface ip71 ip169; do
        if ping -c 1 -W 1 -I "$ip71" "$ip169" >/dev/null 2>&1; then
            echo "  $iface $ip71 -> $ip169 OK"
        else
            echo "  $iface $ip71 -> $ip169 FAIL"
            fail=$((fail+1))
        fi
    done < <(ports_list)
    [ "$fail" -ne 0 ] && { echo "ERROR: $fail port(s) unreachable. check links / iperf servers on 169, then rerun."; exit 1; }

    echo "== stopping old iperf clients =="
    pkill -9 -f "iperf3 -c" 2>/dev/null; pkill -9 -f "iperf -c" 2>/dev/null
    sleep 1

    echo "$(date +%s)" > "$LOGDIR/start_ts"
    local parg=""
    [ "$IPERF_PARALLEL" -gt 1 ] && parg="-P $IPERF_PARALLEL"
    echo "== starting 12 iperf clients for ${TEST_DURATION}s (48h) =="
    echo "client cmd: $IPERF_BIN -c <dst> -B <src> -w $IPERF_WINDOW -i $IPERF_INTERVAL -t $TEST_DURATION -p $IPERF_PORT $parg"
    : > "$LOGDIR/client.pid"
    while read -r iface ip71 ip169; do
        nohup "$IPERF_BIN" -c "$ip169" -B "$ip71" -w "$IPERF_WINDOW" -i "$IPERF_INTERVAL" \
              -t "$TEST_DURATION" -p "$IPERF_PORT" $parg > "$LOGDIR/iperf/$iface.log" 2>&1 &
        echo $! >> "$LOGDIR/client.pid"
    done < <(ports_list)

    sleep 5
    n=$(pgrep -f "$IPERF_BIN -c" 2>/dev/null | wc -l)
    echo "clients running: $n / 12"
    if [ "$n" -lt 12 ]; then echo "WARN: some clients did not start, check $LOGDIR/iperf/*.log"; fi

    bad=0
    while read -r iface ip71 ip169; do
        if grep -qiE 'unable to connect|cannot connect|connection refused|error' "$LOGDIR/iperf/$iface.log" 2>/dev/null; then
            echo "  WARN: $iface connect issue, see $LOGDIR/iperf/$iface.log"
            bad=$((bad+1))
        fi
    done < <(ports_list)
    [ "$bad" -gt 0 ] && echo "WARN: $bad client(s) had connect issues - check iperf servers on 169"

    start_sar
    capture_baseline
    echo "== starting background health monitor =="
    # invoke via bash: scp-pushed script may lack the +x bit
    nohup bash "$SELF" monitor >> "$LOGDIR/check/monitor.log" 2>&1 &
    echo $! > "$LOGDIR/monitor.pid"
    echo "48h test started at $(date '+%F %T'), logs under $LOGDIR"
}

cmd_monitor() {
    SIDE=$(detect_side)
    detect_iperf
    init_dirs
    raise_sockbuf
    echo $$ > "$LOGDIR/monitor.pid"
    local st end
    st=$(start_ts)
    if [ "$st" -eq 0 ]; then
        echo "$(date +%s)" > "$LOGDIR/start_ts"
        st=$(start_ts)
    fi
    end=$((st + TEST_DURATION + 300))
    while :; do
        if [ "$(date +%s)" -ge "$end" ]; then
            echo "$(date '+%F %T') test window finished, final check + report"
            check_snapshot
            [ "$SIDE" = "71" ] && cmd_report
            exit 0
        fi
        check_snapshot
        sleep "$CHECK_INTERVAL"
    done
}

cmd_check() {
    SIDE=$(detect_side)
    detect_iperf
    init_dirs
    check_snapshot
}

# last bandwidth line of an iperf/iperf3 log: "9.87 Gbits/sec"
last_bw() {
    local log=$1 line
    [ -s "$log" ] || { echo "EMPTY"; return; }
    line=$(grep -E 'sender' "$log" | tail -1)
    [ -z "$line" ] && line=$(grep -E '\[SUM\]' "$log" | tail -1)
    [ -z "$line" ] && line=$(grep -E 'bits/sec' "$log" | tail -1)
    echo "$line" | grep -oE '[0-9.]+ [GMK]bits/sec' | tail -1
}

bw_to_g() {
    local v u
    v=$(echo "$1" | awk '{print $1}')
    u=$(echo "$1" | awk '{print $2}')
    case "$u" in
        G*) awk -v v="$v" 'BEGIN{printf "%.3f", v}' ;;
        M*) awk -v v="$v" 'BEGIN{printf "%.3f", v/1000}' ;;
        K*) awk -v v="$v" 'BEGIN{printf "%.6f", v/1000000}' ;;
        *) echo 0 ;;
    esac
}

# count ALERT lines between "### SECTION <name>" markers in check.log
sec_alerts() {
    awk -v s="$1" '
        $0 ~ "### SECTION " s {f=1; next}
        $0 ~ /^### SECTION / && $0 !~ "### SECTION " s {f=0}
        f && /ALERT/ {n++}
        END {print n+0}' "$LOGDIR/check/check.log" 2>/dev/null
}

cmd_status() {
    SIDE=$(detect_side)
    detect_iperf
    echo "side: ${SIDE:-none}   iperf: $IPERF_BIN:$IPERF_PORT   logdir: $LOGDIR"
    echo "elapsed: $(elapsed)s / ${TEST_DURATION}s"
    local iface ip71 ip169 bw
    if [ "$SIDE" = "71" ]; then
        echo "clients: $(pgrep -f "$IPERF_BIN -c" 2>/dev/null | wc -l) / 12"
        echo "last bandwidth per port:"
        while read -r iface ip71 ip169; do
            bw=$(last_bw "$LOGDIR/iperf/$iface.log" 2>/dev/null)
            echo "  $iface: ${bw:-NO_DATA}"
        done < <(ports_list)
    else
        if [ "$IPERF_BIN" = "iperf3" ]; then
            echo "servers: $(pgrep -f "iperf3 -s" 2>/dev/null | wc -l) / 12"
        else
            echo "iperf server: $(pgrep -f "iperf -s" 2>/dev/null | wc -l)"
        fi
    fi
    echo "sar procs: $(pgrep -f 'sar -n' 2>/dev/null | wc -l), monitor procs: $(pgrep -f "$(basename "$SELF") monitor" 2>/dev/null | wc -l)"
    if [ -f "$LOGDIR/check/check.log" ]; then
        echo "check.log: $(grep -c '^==== CHECK' "$LOGDIR/check/check.log") snapshot(s), last: $(tail -1 "$LOGDIR/check/check.log")"
    fi
}

cmd_report() {
    SIDE=$(detect_side)
    detect_iperf
    init_dirs
    local rpt="$LOGDIR/report_$(date +%Y%m%d_%H%M%S).txt"
    {
        echo "=================================================================="
        echo " 10G NIC iperf 48h STRESS TEST REPORT"
        echo "=================================================================="
        echo " generated : $(date '+%F %T')"
        echo " side      : ${SIDE:-none} (iperf=$IPERF_BIN, port=$IPERF_PORT)"
        echo " duration  : ${TEST_DURATION}s = $((TEST_DURATION / 3600))h"
        local st el
        st=$(start_ts)
        el=$(elapsed)
        if [ "$st" -gt 0 ]; then
            echo " start     : $(date -d @$st '+%F %T')"
            echo " elapsed   : ${el}s (window done: $([ "$el" -ge "$TEST_DURATION" ] && echo yes || echo no))"
        else
            echo " start     : n/a (start_ts missing)"
        fi
        echo " threshold : >= ${BW_THRESHOLD_G} Gbit/s per 10G port"
        echo ""

        # ---- criterion 3: simultaneous stress ----
        echo "---- [3] simultaneous stress (criterion) ----"
        local nclients_started=0
        [ -f "$LOGDIR/client.pid" ] && nclients_started=$(wc -l < "$LOGDIR/client.pid")
        echo " clients started together: $nclients_started / 12"
        echo " client pids: $(tr '\n' ' ' < "$LOGDIR/client.pid" 2>/dev/null)"
        echo " still running now: $(pgrep -f "$IPERF_BIN -c" 2>/dev/null | wc -l)"
        echo ""

        # ---- criterion 2: bandwidth ----
        echo "---- [2] bandwidth per port (criterion) ----"
        printf "  %-9s %-16s %s\n" "port" "iperf_bw" "status"
        local iface ip71 ip169 bw g res pass=0
        while read -r iface ip71 ip169; do
            bw=$(last_bw "$LOGDIR/iperf/$iface.log" 2>/dev/null)
            if [ -z "$bw" ] || [ "$bw" = "EMPTY" ]; then
                res="FAIL_NO_DATA"
            else
                g=$(bw_to_g "$bw")
                if awk "BEGIN{exit !($g >= $BW_THRESHOLD_G)}"; then
                    res="PASS"; pass=$((pass+1))
                else
                    res="FAIL($g G)"
                fi
            fi
            printf "  %-9s %-16s %s\n" "$iface" "${bw:-NO_DATA}" "$res"
        done < <(ports_list)
        echo " ports at/above threshold: $pass / 12"
        echo ""

        echo "---- [2b] sar -n EDEV drop analysis (rxdrop/txdrop per second) ----"
        local edev_drops
        edev_drops=$(awk '
            /rxdrop\/s/ {
                for (c=1;c<=NF;c++) {
                    if ($c=="IFACE")  ci=c
                    if ($c=="rxdrop/s") crd=c
                    if ($c=="txdrop/s") ctd=c
                }
                next
            }
            $1 != "Average:" && ci && crd && ctd && $(ci) ~ /^ens/ && ($(crd)+0 > 0 || $(ctd)+0 > 0) {
                print $(ci), "rxdrop="$(crd), "txdrop="$(ctd)
            }' "$LOGDIR/sar/sar_edev.log" 2>/dev/null | sort -u | head -20)
        if [ -n "$edev_drops" ]; then
            echo "$edev_drops" | sed 's/^/  DROP: /'
        elif [ -f "$LOGDIR/sar/sar_edev.log" ]; then
            echo "  OK: no rxdrop/txdrop recorded in sar -n EDEV"
        else
            echo "  note: no sar EDEV log (sysstat not installed?)"
        fi
        echo ""

        echo "---- [2c] sar -n DEV average bandwidth per port (incl. framing overhead) ----"
        while read -r iface ip71 ip169; do
            awk -v i="$iface" '
                /rxkB\/s/ {
                    for (c=1;c<=NF;c++) {
                        if ($c=="IFACE") ci=c
                        if ($c=="rxkB/s") crx=c
                        if ($c=="txkB/s") ctx=c
                    }
                    next
                }
                $1 != "Average:" && ci && crx && ctx && $(ci) == i {
                    rx += $(crx); tx += $(ctx); n++
                }
                END {if (n>0) printf "  %s: avg_rx %.2f Gbit/s  avg_tx %.2f Gbit/s\n", i, rx/n*8/1000000, tx/n*8/1000000}' \
                "$LOGDIR/sar/sar_dev.log" 2>/dev/null
        done < <(ports_list)
        echo ""

        # ---- criterion 1: system / BMC logs ----
        echo "---- [1] system + BMC log health (from monitor snapshots) ----"
        echo " snapshots taken: $(grep -c '^==== CHECK' "$LOGDIR/check/check.log" 2>/dev/null)"
        echo " syslog alerts: $(sec_alerts syslog)   bmc alerts: $(sec_alerts bmc)"
        echo " nic alerts  : $(sec_alerts nic)       ping alerts: $(sec_alerts ping)"
        echo " iperf alerts: $(sec_alerts iperf)"
        if ! command -v ipmitool >/dev/null 2>&1; then
            echo " note: ipmitool not installed - BMC criterion NOT verified"
        fi
        echo ""

        echo "---- [1b] final journalctl sweep over the whole window ----"
        if command -v journalctl >/dev/null 2>&1 && [ "$st" -gt 0 ]; then
            local since_str sweep
            since_str=$(date -d @$st '+%F %T')
            sweep=$(journalctl --since "$since_str" -p err --no-pager 2>/dev/null | grep -iE "$LOG_ERROR_PAT" | grep -ivE "$LOG_EXCLUDE_PAT" | sort -u | head -20)
            if [ -n "$sweep" ]; then
                echo "$sweep" | sed 's/^/  ERR: /'
            else
                echo "  OK: no err-level journalctl entries matching error patterns"
            fi
        else
            echo "  note: journalctl unavailable or start_ts missing"
        fi
        echo ""

        # ---- verdict ----
        echo "---- VERDICT ----"
        local a_sys a_bmc a_nic a_ping a_iperf c1 c2 c3 running_now
        a_sys=$(sec_alerts syslog); a_bmc=$(sec_alerts bmc)
        a_nic=$(sec_alerts nic);    a_ping=$(sec_alerts ping); a_iperf=$(sec_alerts iperf)
        c1="PASS"; [ $((a_sys + a_bmc)) -gt 0 ] && c1="FAIL"
        c2="PASS"
        [ "$pass" -lt 12 ] && c2="FAIL"
        [ $((a_nic + a_ping)) -gt 0 ] && c2="FAIL"
        [ -n "$edev_drops" ] && c2="FAIL"
        c3="PASS"; [ "$nclients_started" -lt 12 ] && c3="FAIL"
        echo "  C1 system normal, no syslog/BMC errors : $c1 (syslog=$a_sys bmc=$a_bmc)"
        echo "  C2 no packet loss, bandwidth >= std    : $c2 (bw_pass=$pass/12 nic=$a_nic ping=$a_ping edev=${edev_drops:+SEEN})"
        echo "  C3 same-business NICs simultaneous     : $c3 (clients_started=$nclients_started/12)"
        running_now=$(pgrep -f "$IPERF_BIN -c" 2>/dev/null | wc -l)
        if [ "$running_now" -gt 0 ]; then
            echo "  WARN: $running_now client(s) still running - this report is INTERIM"
        fi
        if [ "$c1" = "PASS" ] && [ "$c2" = "PASS" ] && [ "$c3" = "PASS" ]; then
            echo "  OVERALL: PASS"
        else
            echo "  OVERALL: FAIL (or interim) - see details above"
        fi
        echo ""
        echo "---- artifacts under $LOGDIR ----"
        ls -la "$LOGDIR" "$LOGDIR/iperf" "$LOGDIR/sar" "$LOGDIR/check" 2>/dev/null
    } > "$rpt"
    echo "report written to $rpt"
    cat "$rpt"
}

cmd_stop() {
    echo "== stopping 48h stress test =="
    [ -f "$LOGDIR/monitor.pid" ] && kill "$(cat "$LOGDIR/monitor.pid")" 2>/dev/null && echo "monitor stopped"
    if [ -f "$LOGDIR/sar.pid" ]; then
        kill $(cat "$LOGDIR/sar.pid") 2>/dev/null && echo "sar collectors stopped"
    fi
    pkill -9 -f "iperf3 -c" 2>/dev/null; pkill -9 -f "iperf3 -s" 2>/dev/null
    pkill -9 -f "iperf -c" 2>/dev/null;  pkill -9 -f "iperf -s" 2>/dev/null
    sleep 1
    echo "remaining iperf procs: $(pgrep -f 'iperf[3]? -[cs]' 2>/dev/null | wc -l)"
    echo "done. test data kept under $LOGDIR"
}

main() {
    case "${1:-}" in
        server)  cmd_server ;;
        client)  cmd_client ;;
        monitor) cmd_monitor ;;
        check)   cmd_check ;;
        status)  cmd_status ;;
        report)  cmd_report ;;
        stop)    cmd_stop ;;
        *)
            echo "usage: $0 {server|client|monitor|check|status|report|stop}"
            echo "  server : on 169 - IPs + iperf servers + sar + monitor"
            echo "  client : on 71  - IPs + precheck + 12x48h clients + sar + monitor"
            echo "  monitor: background health loop (started by server/client)"
            echo "  check  : one health snapshot"
            echo "  status : quick status"
            echo "  report : final PASS/FAIL report (run on 71)"
            echo "  stop   : stop test + collectors"
            exit 1
            ;;
    esac
}

if [ "${STRESS_SKIP_MAIN:-0}" != "1" ]; then
    main "$@"
fi
