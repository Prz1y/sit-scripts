#!/bin/bash
# =============================================================================
# Case 24: 带背景读的热点 Read Disturb
# 用法: sudo ./24_hotspot_read_disturb.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 24: 带背景读的热点Read Disturb"

# datasize=10m, chunksize=1m, runtime=1800s
run_case "24_hotspot_read_disturb_ds10m" \
    sudo ${PERF_BIN} --warmup=1800 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=1800 \
    --regionname=region0 --datasize=10m --chunksize=1m \
    --recordsize=4096 --iosize=1/1 \
    --qd=8/0 --openchunks=1 --rate=40/5000m \
    --regionname=region1 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/16 \
    --qd=32/0 --openchunks=128 --rate=1000/5000m

# datasize=100m, chunksize=4m, runtime=1800s
run_case "24_hotspot_read_disturb_ds100m" \
    sudo ${PERF_BIN} --warmup=1800 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=1800 \
    --regionname=region0 --datasize=100m --chunksize=4m \
    --recordsize=4096 --iosize=1/1 \
    --qd=8/0 --openchunks=1 --rate=40/5000m \
    --regionname=region1 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/16 \
    --qd=32/0 --openchunks=128 --rate=1000/5000m

# datasize=1g, chunksize=4m, runtime=3600s
run_case "24_hotspot_read_disturb_ds1g" \
    sudo ${PERF_BIN} --warmup=1800 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=3600 \
    --regionname=region0 --datasize=1g --chunksize=4m \
    --recordsize=4096 --iosize=1/1 \
    --qd=8/0 --openchunks=1 --rate=40/5000m \
    --regionname=region1 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/16 \
    --qd=32/0 --openchunks=128 --rate=1000/5000m

# datasize=10g, chunksize=4m, runtime=7200s
run_case "24_hotspot_read_disturb_ds10g" \
    sudo ${PERF_BIN} --warmup=1800 --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=7200 \
    --regionname=region0 --datasize=10g --chunksize=4m \
    --recordsize=4096 --iosize=1/1 \
    --qd=8/0 --openchunks=1 --rate=40/5000m \
    --regionname=region1 --datasize=1000g --chunksize=40m \
    --recordsize=4096 --iosize=1/16 \
    --qd=32/0 --openchunks=128 --rate=1000/5000m
