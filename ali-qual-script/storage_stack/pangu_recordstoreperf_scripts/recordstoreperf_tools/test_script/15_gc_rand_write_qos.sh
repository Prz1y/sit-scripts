#!/bin/bash
# =============================================================================
# Case 15: 带 GC QD1 随机写延迟 QoS (6000GB 水位)
# 用法: sudo ./15_gc_rand_write_qos.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 15: 带GC QD1随机写延迟QoS (6000GB水位)"
recordSizeList=(4096 16384)
openChunkCntList=(256 1024 2048)

for openChunkCnt in "${openChunkCntList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        # Step1: 热盘 Prepare (43200s)
        run_case "15_gc_rand_write_qos_oc${openChunkCnt}_rs${recordsize}_step1_prepare" \
            sudo ${PERF_BIN} --enable_ssd_trim=1 --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=43200 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=4096 --iosize=1/1 \
            --qd=1/1 --openchunks=1 \
            --regionname=region1 --datasize=${GC_FILL_GB:-6000}g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/8 --openchunks=256

        # Step2: 正式测试
        run_case "15_gc_rand_write_qos_oc${openChunkCnt}_rs${recordsize}_step2_run" \
            sudo ${PERF_BIN} --warmup=1800 --enable_ssd_trim=1 --ioengine=pangu2 fio ${DEVICE} \
            --runtime=900 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=4096 --iosize=1/1 \
            --qd=1/1 --openchunks=1 \
            --regionname=region1 --datasize=${GC_FILL_GB:-6000}g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/1 --openchunks=${openChunkCnt}
    done
done
