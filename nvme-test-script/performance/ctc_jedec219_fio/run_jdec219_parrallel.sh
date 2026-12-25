#!/bin/bash

if [ $# -ne 1 ];then
    echo "usage: $0 <runtime>"
    echo "usage: $0 <7200s|2h|2d>"
    exit 1
fi

for dev in $(nvme list |egrep -o "nvme[0-9]+n1")
do
    nohup ./ctc_jdec219_fio.sh -j -d $dev -t $1 &
done
