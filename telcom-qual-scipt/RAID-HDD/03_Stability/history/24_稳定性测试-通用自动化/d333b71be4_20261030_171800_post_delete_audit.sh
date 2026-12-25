#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== VDS AFTER VD0 DELETE ==\n'; ps3cli /c1 /vall show all; printf '\n== C1 PHYSICAL DRIVES ==\n'; ps3cli /c1 /e0 /sall show; printf '\n== C3 PHYSICAL DRIVES ==\n'; ps3cli /c3 /e0 /sall show
printf '\n== OS BLOCK DEVICES ==\n'; lsblk -d -o NAME,SIZE,MODEL,SERIAL,WWN; printf '\n== OCCUPANCY ==\n'; ps -eo pid,ppid,etime,stat,cmd --sort=start_time | grep -E '[f]io|[c]tyun_cycle_launch|[c]ycle_test|[d]isk_stress|[b]adblocks' || true