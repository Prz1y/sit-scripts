#!/bin/bash
set -u
export LC_ALL=C
uname -m
command -v rpm2cpio
command -v cpio
command -v rpm
ps -eo pid,comm | awk '$2 ~ /^(fio|ps3cli|hdparm|stressapptest|memtester|badblocks)$/ {print}'
ps3cli /c1 /e65 /s6 show all
