#!/bin/bash
export LC_ALL=C
fio --name=rb_R10 --filename=/dev/sdd --direct=1 --ioengine=libaio --rw=randrw --rwmixread=70 --bs=128k --iodepth=16 --size=4GiB --time_based --runtime=86400 --log_avg_msec=1000 --write_bw_log=/root/rb_io_20261022/rb_R10 --write_iops_log=/root/rb_io_20261022/rb_R10 --output=/root/rb_io_20261022/rb_R10.json --output-format=json
echo "FIO_EXIT=$? end=$(date +%F_%T)" > "/root/rb_io_20261022/rb_R10.exit"
