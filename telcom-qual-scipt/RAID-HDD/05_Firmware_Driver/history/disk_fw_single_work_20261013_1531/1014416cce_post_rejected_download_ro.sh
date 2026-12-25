#!/bin/bash
set -u
export LC_ALL=C
date -Is
ps3cli /call show all
ps3cli /c1 /e65 /s6 show all
ps3cli /c1 /e65 /s6 show smart
ps3cli /c1 /e65 /s6 download help
ipmitool sel elist
printf '\nTEST_WINDOW_KERNEL_LOG\n'
journalctl -k --since '2026-10-13 14:50:00' --no-pager -o short-monotonic
