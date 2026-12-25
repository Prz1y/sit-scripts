#!/bin/bash
set -o pipefail
echo "=== Building lmbench ==="
cd /tmp/lmbench_test
rm -rf lmbench-3.0-a4
tar -xzf lmbench-3.0-a4.tgz

if [ ! -d lmbench-3.0-a4 ]; then
    echo "FAIL: extraction failed"
    exit 1
fi

cd lmbench-3.0-a4

echo "Patching source..."
sed -i 's/llseek/lseek64/g' src/disk.c
sed -i '/LDLIBS=-lm/a LDLIBS="${LDLIBS} -ltirpc"' scripts/build
sed -i '/LDLIBS.*ltirpc/a CFLAGS="${CFLAGS} -I/usr/include/tirpc"' scripts/build

echo "Cleaning..."
make clobber clean 2>/dev/null

echo "Compiling..."
if make 2>&1 | tail -10; then
    if [ -f bin/lat_mem_rd ]; then
        echo ""
        echo "OK: lmbench compiled successfully"
        ls -la bin/lat_mem_rd
    else
        echo "FAIL: bin/lat_mem_rd not found"
        exit 1
    fi
else
    echo "FAIL: make failed"
    exit 1
fi
