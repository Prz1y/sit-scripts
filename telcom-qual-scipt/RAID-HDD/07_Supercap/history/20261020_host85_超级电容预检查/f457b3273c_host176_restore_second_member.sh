#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
base=/root/raid10i_supercap_20261020/single_host
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(cat "$base/recovery/process_exit.txt") == 0 ]]
if pgrep -x fio; then exit 42; fi
ps3cli /c1 /e65 /s4 show all | grep -F 69HV71RF
ps3cli /c1 /e65 /s5 show all | grep -F 66JP3XUL
ps3cli /c1 /v0 show all | grep -F 22a5000155f71d1a
ps3cli /c1 /e65 /s4 set good
ps3cli /c1 /e65 /s4 insert dg=0 array=0 row=0
ps3cli /c1 /e65 /s4 show
ps3cli /c1 /e65 /s4 show rebuild
ps3cli /c1 /v0 show
ps3cli /c1 /e65 /s4 start rebuild help
