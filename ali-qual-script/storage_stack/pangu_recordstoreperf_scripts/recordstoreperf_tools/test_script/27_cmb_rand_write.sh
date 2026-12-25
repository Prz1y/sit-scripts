#!/bin/bash
# =============================================================================
# Case 27: CMB SQ 支持 - 随机写性能对比
# 注意: 运行前需手动执行 nvme admin-passthru 命令使能 CMB
# 用法: sudo ./27_cmb_rand_write.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 27: CMB SQ支持 - 随机写性能对比"
echo "*** 注意: 请确认已执行CMB使能命令并完成上下电 ***"
qdList=(1 8)
recordSizeList=(512 4048 4096 4160 8192 16384 32768 65536 131072 262144 524288 1048576 2097152)

for qd in "${qdList[@]}"; do
    for recordsize in "${recordSizeList[@]}"; do
        # CMB 关闭
        run_case "27_cmb_rand_write_qd${qd}_rs${recordsize}_cmb_off" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=200 \
            --regionname=region0 --datasize=2g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/${qd} --rate=5000/5000m --openchunks=1

        # CMB 开启
        run_case "27_cmb_rand_write_qd${qd}_rs${recordsize}_cmb_on" \
            sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
            --runtime=200 \
            --regionname=region0 --datasize=2g --chunksize=40m \
            --recordsize=${recordsize} --iosize=1/1 \
            --qd=0/${qd} --rate=5000/5000m --openchunks=1 \
            --pangu_chunkserver_SqInCmb=true
    done
done
