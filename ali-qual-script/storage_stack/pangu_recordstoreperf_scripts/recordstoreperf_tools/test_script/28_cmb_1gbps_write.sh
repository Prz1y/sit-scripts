#!/bin/bash
# =============================================================================
# Case 28: CMB SQ 支持 - 1GB/s 限速写对比
# 用法: sudo ./28_cmb_1gbps_write.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 28: CMB SQ支持 - 1GB/s限速写对比"
recordSizeList=(512 4048 4096 4160 8192 16384 32768 65536 131072 262144 524288 1048576 2097152)

for recordsize in "${recordSizeList[@]}"; do
    # CMB 关闭
    run_case "28_cmb_1gbps_write_rs${recordsize}_cmb_off" \
        sudo ${PERF_BIN} --warmup=10 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=200 \
        --regionname=region0 --datasize=2g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --qd=0/8 --rate=5000/1000m --openchunks=8

    # CMB 开启
    run_case "28_cmb_1gbps_write_rs${recordsize}_cmb_on" \
        sudo ${PERF_BIN} --warmup=10 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=200 \
        --regionname=region0 --datasize=2g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --qd=0/8 --rate=5000/1000m --openchunks=8 \
        --pangu_chunkserver_SqInCmb=true
done
