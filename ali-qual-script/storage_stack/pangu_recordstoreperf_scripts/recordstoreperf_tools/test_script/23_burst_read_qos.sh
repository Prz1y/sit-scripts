#!/bin/bash
# =============================================================================
# Case 23: Burst Read QoS
# 用法: sudo ./23_burst_read_qos.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 23: Burst Read QoS"
recordsize=4096

# 场景1: 仅前台限速读 (基线)
run_case "23_burst_read_qos_baseline" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=900 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=${recordsize} --iosize=1/1 \
    --rate=400k --qd=1/0 --openchunks=1

# 场景2: 前台限速读 + 背景随机读
run_case "23_burst_read_qos_with_bg_read" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=900 \
    --regionname=region0 --datasize=20g --chunksize=40m \
    --recordsize=${recordsize} --iosize=1/1 \
    --rate=400k --qd=1/0 --openchunks=1 \
    --regionname=region1 --datasize=40g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=1/0 --openchunks=1

# 场景3: for rate循环，每个rate下执行4条命令
for rate in 100m 200m 300m 400m 500m; do

    # 命令A: 前台读 + 背景读 + 背景写 (无quota读流量)
    run_case "23_burst_read_qos_rate${rate}_no_quota_read" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=900 \
        --regionname=region0 --datasize=20g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --rate=400k --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=40g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/0 --openchunks=1 \
        --regionname=region2 --datasize=100g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/1 --rate=5000/${rate} --openchunks=1

    # 命令B: 前台读 + 背景读 + 背景写 + quota读(QD32)
    run_case "23_burst_read_qos_rate${rate}_quota_read_qd32" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=900 \
        --regionname=region0 --datasize=20g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --rate=400k --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=40g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/0 --openchunks=1 \
        --regionname=region2 --datasize=100g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/1 --rate=5000/${rate} --openchunks=1 \
        --regionname=region3 --datasize=20g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --rate=4m --qd=32/0 --openchunks=1 \
        --quotaInterval=100000

    # 命令C: 前台读 + 背景读 + 背景写 + quota读(QD64)
    run_case "23_burst_read_qos_rate${rate}_quota_read_qd64" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=900 \
        --regionname=region0 --datasize=20g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --rate=400k --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=40g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/0 --openchunks=1 \
        --regionname=region2 --datasize=100g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/1 --rate=5000/${rate} --openchunks=1 \
        --regionname=region3 --datasize=20g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --rate=4m --qd=64/0 --openchunks=1 \
        --quotaInterval=100000

    # 命令D: 前台读 + 背景读 + 背景写 + quota读(QD96)
    run_case "23_burst_read_qos_rate${rate}_quota_read_qd96" \
        sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=900 \
        --regionname=region0 --datasize=20g --chunksize=40m \
        --recordsize=${recordsize} --iosize=1/1 \
        --rate=400k --qd=1/0 --openchunks=1 \
        --regionname=region1 --datasize=40g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/0 --openchunks=1 \
        --regionname=region2 --datasize=100g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/1 --rate=5000/${rate} --openchunks=1 \
        --regionname=region3 --datasize=20g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --rate=4m --qd=96/0 --openchunks=1 \
        --quotaInterval=100000

done