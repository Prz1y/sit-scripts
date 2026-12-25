#!/bin/bash
# Case 25 快速验证: 多流冷热冰分层带GC写放大 disable多流 (格盘+1轮, ds缩小为20g便于命令验证)
source "$(dirname "$0")/_common.sh"

# 格盘
run_case "25_multistream_waf_disable_format" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=10g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/8 --openchunks=128

# 1轮测试 (quick: ds 缩小为20g)
run_case "25_multistream_waf_disable_ds20g_round1" \
    sudo ${PERF_BIN} --enable_init_chunk_mix=1 --warmup=0 \
    --ioengine=pangu2 fio ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/8 --openchunks=128 --rate=5000/300m --hotness=4 \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/8 --openchunks=128 --rate=5000/500m --hotness=6 \
    --regionname=region2 --datasize=20g --chunksize=40m \
    --recordsize=32768 --iosize=1/1 \
    --qd=0/0 --openchunks=128 --hotness=4
