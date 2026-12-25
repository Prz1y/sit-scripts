#!/bin/bash
echo "=== File Status ==="
echo "STREAM:"
if [ -x /tmp/stream_test/stream_c ]; then
    ls -la /tmp/stream_test/stream_c
    echo "  OK"
else
    echo "  MISS - compiling now..."
    cd /tmp/stream_test
    gcc -fopenmp -O3 -DSTREAM_ARRAY_SIZE=800000000 -DNTIMES=20 -mcmodel=large stream.c -o stream_c
    [ -x stream_c ] && echo "  Compiled OK" || echo "  Compile FAILED"
fi

echo ""
echo "MLC:"
if [ -x /tmp/mlc_test/Linux/mlc ]; then
    ls -la /tmp/mlc_test/Linux/mlc
    echo "  OK"
else
    echo "  MISS"
fi

echo ""
echo "lmbench:"
if [ -f /tmp/lmbench_test/lmbench-3.0-a4/bin/lat_mem_rd ]; then
    ls -la /tmp/lmbench_test/lmbench-3.0-a4/bin/lat_mem_rd
    echo "  OK"
else
    echo "  MISS - compiling now..."
    cd /tmp/lmbench_test
    rm -rf lmbench-3.0-a4
    tar -xzf lmbench-3.0-a4.tgz
    cd lmbench-3.0-a4
    if command -v yum >/dev/null 2>&1; then
        yum install -y libtirpc libtirpc-devel 2>/dev/null || true
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y libtirpc libtirpc-devel 2>/dev/null || true
    elif command -v apt-get >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt-get install -y libtirpc-dev 2>/dev/null || true
    fi
    sed -i 's/llseek/lseek64/g' src/disk.c 2>/dev/null
    if ! grep -q "ltirpc" scripts/build 2>/dev/null; then
        sed -i '/LDLIBS=-lm/a LDLIBS="${LDLIBS} -ltirpc"' scripts/build
        sed -i '/LDLIBS.*ltirpc/a CFLAGS="${CFLAGS} -I/usr/include/tirpc"' scripts/build
    fi
    make clobber clean 2>/dev/null
    if make 2>&1 | tail -5; then
        [ -f bin/lat_mem_rd ] && echo "  Compiled OK" || echo "  bin/lat_mem_rd not found"
    else
        echo "  Compile FAILED"
    fi
fi

echo ""
echo "=== MLC quick check ==="
if [ -x /tmp/mlc_test/Linux/mlc ]; then
    /tmp/mlc_test/Linux/mlc --version 2>&1 | head -2
else
    echo "MLC not available"
fi

echo ""
echo "=== Final Summary ==="
echo "  STREAM  : $( [ -x /tmp/stream_test/stream_c ] && echo OK || echo MISS )"
echo "  MLC     : $( [ -x /tmp/mlc_test/Linux/mlc ] && echo OK || echo MISS )"
echo "  lmbench : $( [ -f /tmp/lmbench_test/lmbench-3.0-a4/bin/lat_mem_rd ] && echo OK || echo MISS )"
