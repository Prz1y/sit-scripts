#!/bin/bash
# =============================================================================
# Case 11: 大压力背景读写前台随机读延迟QoS
# 用法: sudo ./11_heavy_bg_rw_read_qos.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 11: 大压力背景读写前台随机读延迟QoS"
rateList=(100 200 300 400 500 600 700 800 900 1000 1100 1200 1300 1400 1500 1600)
recordSizeList=(4096 16384)

for recordsize in "${recordSizeList[@]}"; do
    # Prepare
    run_case "11_heavy_bg_rw_read_qos_prepare_rs${recordsize}" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=300 \
        --regionname=region0 --datasize=200g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=1000g --chunksize=40m \
        --recordsize=4096 --iosize=16/16 --qd=32/0 --openchunks=1 \
        --regionname=region2 --datasize=200g --chunksize=40m \
        --recordsize=4096 --iosize=16/16 --qd=0/1 --rate=5000/1000m

    # No BG Write
    run_case "11_heavy_bg_rw_read_qos_nobgwrite_rs${recordsize}" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
        --runtime=300 \
        --regionname=region0 --datasize=200g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=1000g --chunksize=40m \
        --recordsize=4096 --iosize=16/16 --qd=32/0 --openchunks=1 \
        --rate=3000/5000m \
        --regionname=region2 --datasize=200g --chunksize=40m \
        --recordsize=4096 --iosize=16/16 --qd=0/0

    # With BG Write
    for rate in "${rateList[@]}"; do
        run_case "11_heavy_bg_rw_read_qos_bgwrite${rate}m_rs${recordsize}" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio ${DEVICE} \
            --runtime=300 \
            --regionname=region0 --datasize=200g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 --qd=1/0 --openchunks=1 \
            --regionname=region1 --datasize=1000g --chunksize=40m \
            --recordsize=4096 --iosize=16/16 --qd=32/0 --openchunks=1 \
            --rate=3000/5000m \
            --regionname=region2 --datasize=200g --chunksize=40m \
            --recordsize=4096 --iosize=16/16 --qd=0/2 --rate=5000/${rate}m
    done
done
