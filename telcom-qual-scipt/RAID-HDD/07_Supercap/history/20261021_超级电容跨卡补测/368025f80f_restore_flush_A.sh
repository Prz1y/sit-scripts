#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
set -x
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
[[ $(cat /root/raid10i_supercap_cross_20261021/recovery/process_exit.txt) == 0 ]]
ps3cli /c1 set cacheflushint=4
ps3cli /c1 show cacheflushint
ps3cli /c1 /e65 /s5 abort locate
ps3cli /c1 /vall show
date -Is
