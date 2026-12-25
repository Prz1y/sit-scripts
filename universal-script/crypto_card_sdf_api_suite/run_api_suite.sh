#!/bin/bash
set +e
SRC=/tmp/csm_sdf_api_suite_20261028_092744.c
BIN=/tmp/csm_sdf_api_suite_20261028_092744
PIN=/tmp/csm_usk1_pin_20261028_092744.bin
RUNNER=/tmp/csm_sdf_api_suite_20261028_092744.sh
trap 'rm -f "$BIN" "$SRC" "$PIN" "$RUNNER"' EXIT
printf '%s\n' '[root@localhost ~]# gcc -std=c11 -I/usr/local/include/qcsm-sdf /tmp/csm_sdf_api_suite_20261028_092744.c -L/usr/local/lib -lcsmsdf_shared -Wl,-rpath,/usr/local/lib -o /tmp/csm_sdf_api_suite_20261028_092744'
gcc -std=c11 -I/usr/local/include/qcsm-sdf "$SRC" -L/usr/local/lib -lcsmsdf_shared -Wl,-rpath,/usr/local/lib -o "$BIN"
crc=$?
printf 'COMPILE_EXIT=%s\n' "$crc"
if [ "$crc" -ne 0 ]; then exit "$crc"; fi
printf '\n[root@localhost ~]# /tmp/csm_sdf_api_suite_20261028_092744\n'
"$BIN"
rc=$?
printf 'API_SUITE_EXIT=%s\n' "$rc"
exit "$rc"