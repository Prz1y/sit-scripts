#!/bin/bash
export LC_ALL=C
fio --name=rb_R1 --filename=/dev/sdb --direct=1 --ioengine=libaio --rw=randrw --rwmixread=70 --bs=128k --iodepth=16 --size=16GiB --time_based --runtime=86400 --log_avg_msec=1000 --write_bw_log=/root/rb_io_20261022/rb_R1 --write_iops_log=/root/rb_io_20261022/rb_R1 --output=/root/rb_io_20261022/rb_R1.json --output-format=json
echo "FIO_EXIT=$? end=$(date +%F_%T)" > "/root/rb_io_20261022/rb_R1.exit"
