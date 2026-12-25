#!/bin/bash
#
# 内存性能测试环境配置脚本
# 用途: 下载并编译 STREAM + lmbench，检查 MLC 是否存在
# 服务器: CMXT DDR5-6400 32G RDIMM
#

set -o pipefail

STREAM_DIR="/tmp/stream_test"
LMBENCH_DIR="/tmp/lmbench_test"
MLC_DIR="/tmp/mlc_test"

GCC=$(which gcc 2>/dev/null)
MAKE=$(which make 2>/dev/null)
WGET=$(which wget 2>/dev/null)

RED=''
GREEN=''
NC=''
if [ -t 1 ]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    NC='\033[0m'
fi

ok() { echo -e "${GREEN}[OK]${NC}  $*"; }
fail() { echo -e "${RED}[FAIL]${NC} $*"; }
info() { echo "[INFO] $*"; }

echo "============================================"
echo "  Memory Perf Test - Environment Setup"
echo "  Server: $(hostname)"
echo "  Time:   $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================"
echo ""

# ---- STREAM ----
echo "--- [1/3] STREAM ---"
mkdir -p "$STREAM_DIR"
cd "$STREAM_DIR" || exit 1

if [ -f stream.c ] && [ -x stream_c ]; then
    info "STREAM already compiled, skip"
else
    if [ ! -f stream.c ]; then
        info "Downloading stream.c..."
        if $WGET -q "https://www.cs.virginia.edu/stream/FTP/Code/stream.c" -O stream.c 2>/dev/null; then
            ok "stream.c downloaded"
        else
            # Try mirror
            if $WGET -q "https://raw.githubusercontent.com/jeffhammond/STREAM/master/stream.c" -O stream.c 2>/dev/null; then
                ok "stream.c downloaded (mirror)"
            else
                fail "Cannot download stream.c"
                exit 1
            fi
        fi
    fi

    info "Compiling STREAM (ARRAY_SIZE=800000000, NTIMES=20)..."
    if $GCC -fopenmp -O3 -DSTREAM_ARRAY_SIZE=800000000 -DNTIMES=20 -mcmodel=large \
        stream.c -o stream_c 2>&1; then
        ok "STREAM compiled -> ${STREAM_DIR}/stream_c"
    else
        fail "STREAM compilation failed"
        exit 1
    fi
fi
echo ""

# ---- MLC ----
echo "--- [2/3] MLC ---"
mkdir -p "$MLC_DIR"

MLC_FOUND=false
for candidate in /tmp/mlc/Linux/mlc /root/mlc/Linux/mlc "${MLC_DIR}/mlc"; do
    if [ -f "$candidate" ] && [ -x "$candidate" ]; then
        info "MLC found at: $candidate"
        MLC_FOUND=true
        break
    fi
done

if [ "$MLC_FOUND" = false ]; then
    # Try to download MLC v3.11
    info "MLC not found, trying to download..."
    cd "$MLC_DIR" || exit 1

    # MLC v3.11 download (Intel official)
    if $WGET -q "https://downloadmirror.intel.com/793041/mlc_v3.11.tgz" -O mlc_v3.11.tgz 2>/dev/null; then
        info "Downloaded mlc_v3.11.tgz"
        tar -xzf mlc_v3.11.tgz 2>/dev/null
        if [ -d Linux ] && [ -f Linux/mlc ]; then
            chmod +x Linux/mlc
            ok "MLC extracted -> ${MLC_DIR}/Linux/mlc"
            MLC_FOUND=true
        fi
    fi
fi

if [ "$MLC_FOUND" = false ]; then
    # Try older version
    if $WGET -q "https://downloadmirror.intel.com/736634/mlc_v3.10.tgz" -O mlc_v3.10.tgz 2>/dev/null; then
        info "Downloaded mlc_v3.10.tgz"
        tar -xzf mlc_v3.10.tgz 2>/dev/null
        if [ -d Linux ] && [ -f Linux/mlc ]; then
            chmod +x Linux/mlc
            ok "MLC extracted -> ${MLC_DIR}/Linux/mlc"
            MLC_FOUND=true
        fi
    fi
fi

if [ "$MLC_FOUND" = false ]; then
    info "MLC download failed (Intel proprietary tool, may need manual upload)"
    info "Expected path: /tmp/mlc/Linux/mlc"
fi
echo ""

# ---- lmbench ----
echo "--- [3/3] lmbench ---"
mkdir -p "$LMBENCH_DIR"
cd "$LMBENCH_DIR" || exit 1

if [ -f bin/lat_mem_rd ] && [ -x bin/lat_mem_rd ]; then
    info "lmbench already compiled, skip"
else
    # Remove old dir if exists
    rm -rf lmbench-3.0-a4 lmbench-3.0-a4.tgz

    info "Downloading lmbench-3.0-a4..."
    if $WGET -q "https://sourceforge.net/projects/lmbench/files/OldFiles/lmbench-3.0-a4.tgz/download" \
        -O lmbench-3.0-a4.tgz 2>/dev/null; then
        ok "lmbench downloaded"
    else
        fail "Cannot download lmbench"
        echo ""
        echo "--- Setup Summary ---"
        echo "  STREAM : compiled at ${STREAM_DIR}/stream_c"
        echo "  MLC    : ${MLC_FOUND:+found}${MLC_FOUND:-NOT found (need manual upload)}"
        echo "  lmbench: download failed"
        exit 1
    fi

    tar -xzf lmbench-3.0-a4.tgz
    cd lmbench-3.0-a4 || exit 1

    info "Installing dependencies..."
    if command -v yum >/dev/null 2>&1; then
        yum install -y libtirpc libtirpc-devel 2>/dev/null || true
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y libtirpc libtirpc-devel 2>/dev/null || true
    elif command -v apt-get >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt-get install -y libtirpc-dev 2>/dev/null || true
    fi

    info "Patching lmbench source..."
    # disk.c: llseek -> lseek64
    if [ -f src/disk.c ]; then
        sed -i 's/llseek/lseek64/g' src/disk.c 2>/dev/null || true
    fi

    # scripts/build: add libtirpc
    if [ -f scripts/build ]; then
        if ! grep -q "ltirpc" scripts/build 2>/dev/null; then
            sed -i '/LDLIBS=-lm/a LDLIBS="${LDLIBS} -ltirpc"' scripts/build 2>/dev/null || true
            # Add CFLAGS line right after the LDLIBS line we just added
            sed -i '/LDLIBS.*ltirpc/a CFLAGS="${CFLAGS} -I/usr/include/tirpc"' scripts/build 2>/dev/null || true
        fi
    fi

    info "Compiling lmbench..."
    make clobber clean 2>/dev/null || true
    if make 2>&1 | tail -5; then
        if [ -f bin/lat_mem_rd ]; then
            ok "lmbench compiled -> ${LMBENCH_DIR}/lmbench-3.0-a4/bin/lat_mem_rd"
        else
            fail "lmbench bin/lat_mem_rd not found after make"
            exit 1
        fi
    else
        fail "lmbench compilation failed"
        exit 1
    fi
fi

echo ""
echo "============================================"
echo "  Setup Complete"
echo "============================================"
echo "  STREAM  : ${STREAM_DIR}/stream_c"
echo "  MLC     : ${MLC_FOUND:+${MLC_DIR}/Linux/mlc}${MLC_FOUND:-NOT found (need manual upload)}"
echo "  lmbench : ${LMBENCH_DIR}/lmbench-3.0-a4/bin/lat_mem_rd"
echo ""
echo "  Ready to run: bash /tmp/memory_perf_test.sh --run"
echo "============================================"
