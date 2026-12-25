#!/bin/bash
# =============================================================================
# Case 26: 多流冷热冰分层带 GC 写放大 (enable 多流)
# 用法: sudo ./26_multistream_waf_enable.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 26: 多流冷热冰分层带GC写放大 (enable多流)"
dataSizeList=(3980 4380 4780 5180 5580 5980 6380 6780)

# 格盘
run_case "26_multistream_waf_enable_format" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=60 \
    --regionname=region0 --datasize=10g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/8 --openchunks=128

# 各水位 12 轮测试
for dataSize in "${dataSizeList[@]}"; do
    for num in $(seq 1 12); do
        run_case "26_multistream_waf_enable_ds${dataSize}g_round${num}" \
            sudo ${PERF_BIN} --enable_init_chunk_mix=1 --warmup=30 \
            --ioengine=pangu2 fio ${DEVICE} \
            --runtime=1800 \
            --regionname=region0 --datasize=${dataSize}g --chunksize=40m \
            --recordsize=32768 --iosize=1/1 \
            --qd=0/8 --openchunks=128 --rate=5000/300m --hotness=4 \
            --regionname=region1 --datasize=20g --chunksize=40m \
            --recordsize=4096 --iosize=1/1 \
            --qd=0/8 --openchunks=128 --rate=5000/500m --hotness=6 \
            --regionname=region2 --datasize=1000g --chunksize=40m \
            --recordsize=32768 --iosize=1/1 \
            --qd=0/0 --openchunks=128 --hotness=4 \
            --pangu_chunkserver_EnableDirective=1
    done
done
