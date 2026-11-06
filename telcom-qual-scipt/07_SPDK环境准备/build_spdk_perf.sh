#!/bin/bash
set -uo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
mkdir -p "$LOG_DIR"
cd /root/spdk || exit 2
exec > >(tee -a "$LOG_DIR/build.log") 2>&1
export PATH="$LOG_DIR/venv/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
printf 'BuildStarted=%s\n' "$(date -Is)"
printf 'SourceTag=%s\nSourceCommit=%s\n' "$(git describe --tags --exact-match HEAD)" "$(git rev-parse HEAD)"
./configure --without-nvme-cuse > "$LOG_DIR/configure.log" 2>&1
rc=$?
printf 'ConfigureExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/configure.exit"
if (( rc != 0 )); then
    printf 'BuildExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/build.exit"
    tail -120 "$LOG_DIR/configure.log"
    exit "$rc"
fi
tail -35 "$LOG_DIR/configure.log"
make -j16 > "$LOG_DIR/make_perf.log" 2>&1
rc=$?
printf 'BuildExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/build.exit"
if (( rc != 0 )); then tail -160 "$LOG_DIR/make_perf.log"; exit "$rc"; fi
tail -50 "$LOG_DIR/make_perf.log"
file /root/spdk/build/bin/spdk_nvme_perf | tee "$LOG_DIR/perf_file.txt"
ldd /root/spdk/build/bin/spdk_nvme_perf | tee "$LOG_DIR/perf_ldd.txt"
sha256sum /root/spdk/build/bin/spdk_nvme_perf | tee "$LOG_DIR/perf_sha256.txt"
/root/spdk/build/bin/spdk_nvme_perf -h > "$LOG_DIR/perf_help.txt" 2>&1
rc=$?
printf 'HelpExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/perf_help.exit"
if (( rc != 0 )); then tail -80 "$LOG_DIR/perf_help.txt"; exit "$rc"; fi
grep -E -- '(^|[[:space:]])(-q|-s|-w|-M|-t|-o|-r)([[:space:],]|$)' "$LOG_DIR/perf_help.txt" | head -40 | tee "$LOG_DIR/perf_case_options.txt"
date -Is
