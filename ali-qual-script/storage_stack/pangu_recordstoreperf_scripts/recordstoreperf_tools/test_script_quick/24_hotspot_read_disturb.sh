#!/bin/bash
# Case 24 快速验证: 带背景读的热点Read Disturb (ds=10m, region1 缩小为20g便于命令验证)
source "$(dirname "$0")/_common.sh"

run_case "24_hotspot_read_disturb_ds10m" \
    sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=10m --chunksize=1m \
    --recordsize=4096 --iosize=1/1 \
    --qd=8/0 --openchunks=1 --rate=40/5000m \
    --regionname=region1 --datasize=20g --chunksize=40m \
    --recordsize=4096 --iosize=1/16 \
    --qd=32/0 --openchunks=128 --rate=1000/5000m
