#!/bin/bash
set -uo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG_DIR/clone.log") 2>&1
date -Is
if [[ -e /root/spdk ]]; then
    echo "Refusing to overwrite existing /root/spdk"
    exit 2
fi
export GIT_TERMINAL_PROMPT=0
timeout 180 git clone --branch v26.05 --depth 1 --recurse-submodules --shallow-submodules https://github.com/spdk/spdk /root/spdk
rc=$?
printf 'CloneExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/clone.exit"
if (( rc != 0 )); then exit "$rc"; fi
cd /root/spdk || exit 2
printf 'Tag=%s\nCommit=%s\n' "$(git describe --tags --exact-match HEAD)" "$(git rev-parse HEAD)" | tee "$LOG_DIR/source_revision.txt"
git submodule status | tee "$LOG_DIR/submodules.txt"
grep -nE 'distro|rhel|fedora|centos|dnf|yum|pkg_install' scripts/pkgdep.sh | head -100 > "$LOG_DIR/pkgdep_platform.txt"
date -Is
