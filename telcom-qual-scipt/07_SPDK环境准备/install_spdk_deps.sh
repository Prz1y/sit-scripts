#!/bin/bash
set -uo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG_DIR/dependencies.log") 2>&1
date -Is
dnf -y --setopt=install_weak_deps=False \
    --exclude=python3 --exclude=python3-devel --exclude=python3-pip \
    --exclude=python3-unversioned-command \
    --exclude=openssl --exclude=openssl-devel --exclude=openssl-libs \
    --exclude=ncurses --exclude=ncurses-base --exclude=ncurses-devel \
    --exclude=ncurses-libs \
    install CUnit-devel json-c-devel libcmocka-devel meson nasm ninja-build \
    python3-pexpect python3-pyelftools uuid-devel help2man
rc=$?
printf 'DependencyInstallExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/dependencies.exit"
exit "$rc"
