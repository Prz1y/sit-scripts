#!/bin/bash
set -u
export LC_ALL=C
date -Is
command -v hdparm
hdparm -V
hdparm --help
ps3cli /c1 /e65 /s6 show all
ps3cli /c1 /v1 show all
ps3cli /c1 /vall show bgi
ps3cli /c1 /vall show init
ps3cli /c1 /vall show cc
ps -eo pid,comm | awk '$2 ~ /^(fio|ps3cli|hdparm|stressapptest|memtester|badblocks)$/ {print}'
