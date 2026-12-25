#!/bin/bash
set -uo pipefail
LOG_DIR=/root/tools/spdk_setup_20261029_1405
mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG_DIR/dependencies.log") 2>&1
date -Is
if command -v dnf >/dev/null 2>&1; then
    dnf -y --setopt=install_weak_deps=False \
        --exclude=python3 --exclude=python3-devel --exclude=python3-pip \
        --exclude=python3-unversioned-command \
        --exclude=openssl --exclude=openssl-devel --exclude=openssl-libs \
        --exclude=ncurses --exclude=ncurses-base --exclude=ncurses-devel \
        --exclude=ncurses-libs \
        install CUnit-devel json-c-devel libcmocka-devel meson nasm ninja-build \
        python3-pexpect python3-pyelftools uuid-devel help2man
    rc=$?
elif command -v yum >/dev/null 2>&1; then
    yum -y \
        --exclude=python3 --exclude=python3-devel --exclude=python3-pip \
        --exclude=python3-unversioned-command \
        --exclude=openssl --exclude=openssl-devel --exclude=openssl-libs \
        --exclude=ncurses --exclude=ncurses-base --exclude=ncurses-devel \
        --exclude=ncurses-libs \
        install CUnit-devel json-c-devel libcmocka-devel meson nasm ninja-build \
        python3-pexpect python3-pyelftools uuid-devel help2man
    rc=$?
elif command -v apt-get >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        libcunit1-dev libjson-c-dev libcmocka-dev meson nasm ninja-build \
        python3-pexpect python3-pyelftools uuid-dev help2man
    rc=$?
else
    echo "ERROR: No supported package manager found (dnf/yum/apt-get)." >&2
    rc=1
fi
printf 'DependencyInstallExit=%s\nFinished=%s\n' "$rc" "$(date -Is)" > "$LOG_DIR/dependencies.exit"
exit "$rc"
