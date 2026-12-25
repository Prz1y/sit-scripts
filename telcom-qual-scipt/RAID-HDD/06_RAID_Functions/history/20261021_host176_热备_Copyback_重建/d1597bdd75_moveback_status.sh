#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
date -Is
ps3cli /c1 /e65 /s4 show moveback | tee copyback/progress/moveback_s4.txt
ps3cli /c1 /e65 /s13 show moveback | tee copyback/progress/moveback_s13.txt
ps3cli /c1 /e65 /s4 show all > copyback/progress/s4_latest.txt
ps3cli /c1 /e65 /s13 show all > copyback/progress/s13_latest.txt
ps3cli /c1 /v0 show all > copyback/progress/v0_latest.txt
ps3cli /c1 show events type=latest count=80 > copyback/progress/events_latest.txt
grep -Ei 'Event Description.*(copy|replace|moveback)' copyback/progress/events_latest.txt || true
date -Is
