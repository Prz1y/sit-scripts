#!/bin/bash
# =============================================================================
# Case 35: 带 GC 读写混合吞吐 + 小 IO 探针 (Read:Write = 1:3)
# 用法: sudo ./35_gc_mixed_rw_with_small_io_probe_1_3.sh <deviceId>
# =============================================================================
source "$(dirname "$0")/_common.sh"

echo ">>> Case 35: 带GC读写混合吞吐 + 4K/8K/16K小IO探针 (1:3, ${GC_FILL_GB:-6000}GB水位)"

gcFillGb=${GC_FILL_GB:-6000}
fgReadGb=1000
probeGb=10
probeTotalGb=$((probeGb * 3))
gcWriteGb=$((gcFillGb - fgReadGb - probeTotalGb))
[ "${gcWriteGb}" -gt 0 ] 2>/dev/null || { echo "[FAIL] GC_FILL_GB=${gcFillGb} 过小，需大于 $((fgReadGb + probeTotalGb))"; exit 1; }
ratioName=1_3
rateList=(
    "30 90"
    "60 180"
    "90 270"
    "120 360"
    "150 450"
    "180 540"
    "210 630"
    "240 720"
    "270 810"
    "300 900"
    "330 990"
    "360 1080"
    "390 1170"
    "420 1260"
    "450 1350"
    "480 1440"
    "510 1530"
    "540 1620"
)

for ratePair in "${rateList[@]}"; do
    read -r readBw writeBw <<< "${ratePair}"
    run_case "35_gc_mixed_rw_probe_ratio${ratioName}_r${readBw}m_w${writeBw}m" \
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
