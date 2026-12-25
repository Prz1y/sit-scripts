#!/bin/bash
# =============================================================================
# Case 30: E2E Sector CRC 支持 - 随机读 QoS
# 注意: 运行前需手动 format 到 4096+16 LBA format
# 用法: sudo ./30_e2ecrc_rand_read_qos.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 30: E2E Sector CRC支持 - 随机读QoS"
echo "*** 注意: 请确认已执行nvme admin-passthru命令并format到4096+16 LBA format ***"
recordSizeList=(4096 16384)
qdList=(1 8)

for recordsize in "${recordSizeList[@]}"; do
    for qd in "${qdList[@]}"; do
        # Step1: 写满 6000GB
        run_case "30_e2ecrc_rand_read_qos_rs${recordsize}_qd${qd}_step1_fillup" \
            sudo ${PERF_BIN} --e2ecrc=1 --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=28800 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/0 --openchunks=1 \
            --regionname=region1 --datasize=6000g --chunksize=40m \
            --recordsize=65536 --iosize=1/1 \
            --qd=0/1 --openchunks=128

        # Step2: 正式测试
        run_case "30_e2ecrc_rand_read_qos_rs${recordsize}_qd${qd}_step2_run" \
            sudo ${PERF_BIN} --warmup=900 --e2ecrc=1 --ioengine=pangu2 fio ${DEVICE} \
            --runtime=900 \
            --regionname=region0 --datasize=20g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=${qd}/${qd} --openchunks=128 \
            --regionname=region1 --datasize=6000g --chunksize=40m \
            --recordsize=65536 --iosize=1/1 \
            --qd=0/1 --rate=5000/800m --openchunks=128
    done
done
