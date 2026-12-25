#!/bin/bash
# =============================================================================
# Case 31: Priority Read 打标 - 随机读 QoS
# 用法: sudo ./31_priority_read_qos.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 31: Priority Read打标 - 随机读QoS"
recordSizeList=(4096 16384)
qdList=(1 8)

for recordsize in "${recordSizeList[@]}"; do
    for qd in "${qdList[@]}"; do
        # Step1: 写满 6000GB
        run_case "31_priority_read_qos_rs${recordsize}_qd${qd}_step1_fillup" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=28800 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/0 --openchunks=1 \
            --regionname=region1 --datasize=6000g --chunksize=40m \
            --recordsize=16384 --iosize=1/1 \
            --qd=0/1 --openchunks=128

        # Step2: 正式测试
        run_case "31_priority_read_qos_rs${recordsize}_qd${qd}_step2_run" \
            sudo ${PERF_BIN} --warmup=900 --ioengine=pangu2 fio ${DEVICE} \
            --runtime=900 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=${qd}/${qd} --openchunks=128 \
            --regionname=region1 --datasize=6000g --chunksize=40m \
            --recordsize=16384 --iosize=1/1 \
            --qd=1/1 --rate=5000/800m --openchunks=128 \
            --pangu_chunkserver_EnablePriorityRead=true
    done
done
