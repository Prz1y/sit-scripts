#!/bin/bash
set -u
export LC_ALL=C
base=/root/raid10i_item10_os_20261020/oob_s0
mkdir -p "$base"
printf 'CHECKED_AT='; date -Is
ps3cli /c1 /e0 /s0 show all | grep -E "^\|0:0|SN *=" | head -3
ps3cli /c1 /v0 show all | grep -E "^\|0/0" | head -2
ps3cli /c1 /e0 /sall show | grep -E "^\|0:[0-7]" | awk '{print $1,$3,$4}'
ipmitool sel elist | tail -4
