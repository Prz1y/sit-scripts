#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_bootdrive_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
set -x
ps3cli /c1 /e65 /s15 set bootdrive=on
ps3cli /c1 show bootdrive
