#!/bin/bash
# =============================================================================
# Case 05: 背景写流量下的随机读
# 用法: sudo ./05_rand_read_with_bgwrite.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 05: 背景写流量下随机读"
rateList=(100 800 1600)             #(100 200 300 400 500 600 700 800 900 1000 1100 1200 1300 1400 1500 1600)
recordSizeList=(4048 16384)         #(4048 4096 16384 32768 65536 131072 524288)
qdList=(1 8)                        #(1 4 8)

# No BG Write
for qd in "${qdList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        run_case "05_rand_read_no_bgwrite_qd${qd}_rs${recordsize}" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=200 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=${qd}/0 --rate=5000/5000m --openchunks=1
    done
done

# With BG Write
for qd in "${qdList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        for rate in "${rateList[@]}"; do
            run_case "05_rand_read_bgwrite${rate}m_qd${qd}_rs${recordsize}" \
                sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
                --runtime=200 \
                --regionname=region0 --datasize=20g --chunksize=40m \
                --recordsize=${recordsize} --iosize=1/1 \
                --qd=${qd}/0 --rate=5000/5000m --openchunks=1 \
                --regionname=region1 --datasize=20g --chunksize=40m \
                --recordsize=65536 --iosize=1/1 \
                --qd=0/1 --rate=5000/${rate}m --openchunks=1
        done
    done
done
