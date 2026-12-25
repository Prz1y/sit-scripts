#!/bin/bash
# =============================================================================
# Case 06: 小写大读
# 用法: sudo ./06_small_write_large_read.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 06: 小写大读"
openChunkList=(1 256)
recordSizeList=(512 1024 2048 4096)

# recordsize -> iosize 映射(保持单次 IO ~128KB)。用 case 替代关联数组，兼容 bash 3.2
iosize_for() {
    case "$1" in
        512)  echo 256 ;;
        1024) echo 128 ;;
        2048) echo 64  ;;
        4096) echo 32  ;;
        *)    echo 1   ;;
    esac
}

for openChunk in "${openChunkList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        iosize=$(iosize_for "${recordsize}")
        run_case "06_small_write_large_read_rs${recordsize}_openchunk${openChunk}" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=300 \
            --regionname=region0 --datasize=5g --chunksize=4m \
            --recordsize=${recordsize} --iosize=${iosize}/1 \
            --qd=1/1 --openchunks=${openChunk} --rate=5000/100m \
            --regionname=region1 --datasize=200g --chunksize=40m \
            --recordsize=4096 --iosize=16/16 --qd=0/0
    done
done
