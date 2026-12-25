#!/bin/bash

DURATION=30000
LOG_FILE="fio_stress_$(date +%Y%m%d_%H%M).log"

echo "日志: $LOG_FILE"
echo "----------------------------------------"

{
    echo "[$(date)] 启动 fio 压力测试，持续 ${DURATION} 秒..."
    
    # 直接运行一次 fio，让它跑满 DURATION 秒
    fio --name=heavy_stress \
        --ioengine=libaio \
        --direct=1 \
        --rw=randrw \
        --rwmixread=50 \
        --bs=4k \
        --numjobs=16 \
        --runtime=$DURATION \
        --time_based \
        --group_reporting \
        --iodepth=64 \
        --filename=/dev/sdb \
        --sync=0 \
        --norandommap \
        --refill_buffers \
        --overwrite=0

    echo "[$(date)] fio 测试完成！"
} 2>&1 | tee "$LOG_FILE"

echo "----------------------------------------"
echo "日志已保存至: $LOG_FILE"