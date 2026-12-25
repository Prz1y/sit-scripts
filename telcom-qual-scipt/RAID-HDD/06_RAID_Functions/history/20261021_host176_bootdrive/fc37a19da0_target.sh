#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s15 show all
ps3cli /c1 /e65 /s15 set help
ps3cli /c1 /v11 set help
ps -eo pid,ppid,comm,args | grep -E 'fio|dd |raid10i|supercap|hdd_fio|stress|reboot' | grep -v grep || true
