#!/bin/bash
# =============================================================================
# Case 14: 带 GC 背景写随机读 QoS (6000GB 水位)
# 用法: sudo ./14_gc_rand_read_qos.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 14: 带GC背景写随机读QoS (6000GB水位)"
recordSizeList=(4096 16384)
qdList=(1 4 8)

for recordsize in "${recordSizeList[@]}"; do
    for qd in "${qdList[@]}"; do
        # Step1: 写满6000GB
        run_case "14_gc_rand_read_qos_rs${recordsize}_qd${qd}_step1_fillup" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=28800 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/0 --openchunks=1 \
            --regionname=region1 --datasize=${GC_FILL_GB:-6000}g --chunksize=40m \
            --recordsize=65536 --iosize=1/1 \
            --qd=0/1 --openchunks=128

        # Step2: No GC 基线
        run_case "14_gc_rand_read_qos_rs${recordsize}_qd${qd}_step2_nogc" \
            sudo ${PERF_BIN} --warmup=900 --ioengine=pangu2 fio ${DEVICE} \
            --runtime=900 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=${qd}/0 --openchunks=1 \
            --regionname=region1 --datasize=${GC_FILL_GB:-6000}g --chunksize=40m \
            --recordsize=65536 --iosize=1/1 \
            --qd=0/0

        # Step3: 不同GC带宽
        for rate in 100m 200m 300m 400m 500m 600m 700m 800m; do
            run_case "14_gc_rand_read_qos_rs${recordsize}_qd${qd}_gcbw${rate}" \
                sudo ${PERF_BIN} --warmup=900 --ioengine=pangu2 fio ${DEVICE} \
                --runtime=900 \
                --regionname=region0 --datasize=20g --chunksize=40m \
                --recordsize=${recordsize} --iosize=1/1 \
                --qd=${qd}/0 --openchunks=1 \
                --regionname=region1 --datasize=${GC_FILL_GB:-6000}g --chunksize=40m \
                --recordsize=65536 --iosize=1/1 \
                --qd=0/1 --rate=5000/${rate} --openchunks=128
        done
    done
done
