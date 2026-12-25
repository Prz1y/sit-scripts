#!/bin/bash
# Cable plug/unplug stability test
# Runs on 169 (ping initiator), monitors link to 71 ens6f0 (192.168.60.71)
# User unplugs/replugs cable 20 times; script records each DOWN/UP event.
TARGET="${TARGET:-192.168.60.106}"
SRC="${SRC:-192.168.60.169}"
LOGFILE=/root/cable_test_results.txt
ROUNDS=20
POLL_INTERVAL=0.5

echo "=== Cable plug/unplug test $(date '+%F %T') ===" | tee $LOGFILE
echo "Target: $TARGET (71 ens6f0), Source: $SRC (169 ens6f0), Rounds: $ROUNDS" | tee -a $LOGFILE

# Initial connectivity check
echo -n "Initial link check: " | tee -a $LOGFILE
if ping -c 3 -W 2 -I $SRC $TARGET > /dev/null 2>&1; then
    echo "UP (OK)" | tee -a $LOGFILE
else
    echo "FAILED - link not up, abort" | tee -a $LOGFILE
    exit 1
fi

round=0
state=UP
last_change=$(date +%s)
echo "" | tee -a $LOGFILE
echo "READY - start unplugging and replugging the cable now. Need $ROUNDS unplug events." | tee -a $LOGFILE
echo "Each unplug must cause ping FAIL, each replug must bring ping BACK." | tee -a $LOGFILE

while [ $round -lt $ROUNDS ]; do
    if ping -c 1 -W 1 -I $SRC $TARGET > /dev/null 2>&1; then
        cur=UP
    else
        cur=DOWN
    fi
    now=$(date +%s)
    if [ "$cur" != "$state" ]; then
        if [ "$cur" = "DOWN" ]; then
            round=$((round+1))
            echo "[$(date '+%F %T')] ROUND $round: LINK DOWN (unplug detected, ${now}s since last change)" | tee -a $LOGFILE
        else
            echo "[$(date '+%F %T')] ROUND $round: LINK UP (replug recovered, was down ${now}s)" | tee -a $LOGFILE
        fi
        state=$cur
        last_change=$now
    fi
    sleep $POLL_INTERVAL
done

echo "" | tee -a $LOGFILE
echo "=== TEST COMPLETE: $round unplug events recorded ===" | tee -a $LOGFILE

# Wait for final replug recovery if last state was DOWN (script exits on 20th DOWN)
if [ "$state" = "DOWN" ]; then
    while ! ping -c 1 -W 1 -I $SRC $TARGET > /dev/null 2>&1; do
        sleep $POLL_INTERVAL
    done
    echo "[$(date '+%F %T')] ROUND $round: LINK UP (final replug recovered)" | tee -a $LOGFILE
fi

DOWN_N=$(grep -c "LINK DOWN" $LOGFILE)
UP_N=$(grep -c "LINK UP" $LOGFILE)
if [ "$DOWN_N" -ge "$ROUNDS" ] && [ "$UP_N" -ge "$ROUNDS" ]; then
    echo "RESULT: PASS ($DOWN_N unplug + $UP_N replug events, all detected)" | tee -a $LOGFILE
else
    echo "RESULT: FAIL (down=$DOWN_N up=$UP_N, need $ROUNDS each)" | tee -a $LOGFILE
fi
