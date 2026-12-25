#!/bin/bash
# Case 27 快速验证: CMB SQ随机写 (qd=1, rs=4096, CMB off + CMB on)
source "$(dirname "$0")/_common.sh"

echo "*** 注意: 请确认已执行CMB使能命令并完成上下电 ***"

# CMB 关闭
run_case "27_cmb_rand_write_qd1_rs4096_cmb_off" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=2g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/1 --rate=5000/5000m --openchunks=1

# CMB 开启
run_case "27_cmb_rand_write_qd1_rs4096_cmb_on" \
    sudo ${PERF_BIN} --ioengine=pangu2 fio_clean ${DEVICE} \
    --runtime=10 \
    --regionname=region0 --datasize=2g --chunksize=40m \
    --recordsize=4096 --iosize=1/1 \
    --qd=0/1 --rate=5000/5000m --openchunks=1 \
    --pangu_chunkserver_SqInCmb=true
