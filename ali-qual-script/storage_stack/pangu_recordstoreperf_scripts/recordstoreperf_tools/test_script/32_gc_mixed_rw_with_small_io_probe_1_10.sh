#!/bin/bash
# =============================================================================
# Case 32: 带 GC 读写混合吞吐 + 小 IO 探针 (Read:Write = 1:10)
# 用法: sudo ./32_gc_mixed_rw_with_small_io_probe_1_10.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 32: 带GC读写混合吞吐 + 4K/8K/16K小IO探针 (1:10, ${GC_FILL_GB:-6000}GB水位)"

gcFillGb=${GC_FILL_GB:-6000}
fgReadGb=1000
probeGb=10
probeTotalGb=$((probeGb * 3))
gcWriteGb=$((gcFillGb - fgReadGb - probeTotalGb))
[ "${gcWriteGb}" -gt 0 ] 2>/dev/null || { echo "[FAIL] GC_FILL_GB=${gcFillGb} 过小，需大于 $((fgReadGb + probeTotalGb))"; exit 1; }
ratioName=1_10
rateList=(
    "10 100"
    "20 200"
    "30 300"
    "40 400"
    "50 500"
    "60 600"
    "70 700"
    "80 800"
    "90 900"
    "100 1000"
    "110 1100"
    "120 1200"
    "130 1300"
    "140 1400"
    "150 1500"
    "160 1600"
)

for ratePair in "${rateList[@]}"; do
    read -r readBw writeBw <<< "${ratePair}"
    run_case "32_gc_mixed_rw_probe_ratio${ratioName}_r${readBw}m_w${writeBw}m" \
        sudo ${PERF_BIN} --warmup=0 --ioengine=pangu2 fio_clean ${DEVICE} \
        --runtime=900 \
        --regionname=region0 --datasize=${fgReadGb}g --chunksize=40m \
        --recordsize=16384 --iosize=1/1 \
        --qd=16/0 --rate=${readBw}/5000m --openchunks=1 \
        --regionname=region1 --datasize=${gcWriteGb}g --chunksize=40m \
        --recordsize=65536 --iosize=1/1 \
        --qd=0/8 --rate=5000/${writeBw}m --openchunks=8 \
        --regionname=region2 --datasize=${probeGb}g --chunksize=40m \
        --recordsize=4096 --iosize=1/1 \
        --qd=1/1 --rate=4/4m --openchunks=1 \
        --regionname=region3 --datasize=${probeGb}g --chunksize=40m \
        --recordsize=8192 --iosize=1/1 \
        --qd=1/1 --rate=8/8m --openchunks=1 \
        --regionname=region4 --datasize=${probeGb}g --chunksize=40m \
        --recordsize=16384 --iosize=1/1 \
        --qd=1/1 --rate=16/16m --openchunks=1
done
