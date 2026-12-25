#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
cd /root/raid10i_spare_rebuild_20261021
date -Is
ps3cli /c1 /fall show | tee os_io/baseline/foreign.txt
ps3cli /c1 /fall show all | tee os_io/baseline/foreign_all.txt
ps3cli /c1 /fall help > os_io/baseline/foreign_help.txt
cat os_io/baseline/foreign_help.txt
