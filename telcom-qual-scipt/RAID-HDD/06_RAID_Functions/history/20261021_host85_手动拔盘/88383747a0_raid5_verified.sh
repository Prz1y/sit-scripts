#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_manualpull_20261021/raid5
set -x
ps3cli /c1 /v1 show all | tee "$base/rebuilt_v1.txt"
grep -F 225d000155366a59 "$base/rebuilt_v1.txt"
grep -E '\|1/1[[:space:]]*\|RAID5[[:space:]]*\|Optl' "$base/rebuilt_v1.txt"
ps3cli /c1 /e0 /s3 show all > "$base/rebuilt_s3.txt"
ps3cli /c1 /e0 /s3 show rebuild > "$base/rebuild_finished.txt"
ps3cli /c1 show events type=latest count=50 > "$base/events_rebuilt.txt"
ipmitool sel elist > "$base/sel_rebuilt.txt"
grep -E 'Rebuild completed|Rebuild started|now OPTIMAL' "$base/events_rebuilt.txt"
tail -10 "$base/sel_rebuilt.txt"
