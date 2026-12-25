#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
ps3cli /c1 /e65 /s4 abort help | tee os_io/baseline/pd_abort_help.txt
