#!/bin/bash

cpwd=$(cd $(dirname $0);pwd)
cd $cpwd

IS_JDEC219_STRESS=false

usage()
{
    echo "$0 [-h help] [-j jdec219_fio_test] [-d nvme_device_name] [-t fio_runtime]"
    echo "example:"
    echo "usage: $0 -h"
    echo "run jdec219 fio test: $0 -j -d nvme0n1 -t 2d"
    exit
}

while getopts "hjd:t:" arg
do
    case $arg in
        h)
        usage;;
        j)
        IS_JDEC219_STRESS=true;;
        d)
        dev=${OPTARG};;
        t)
        runtime=${OPTARG};;
    esac
done

jdec219_fio_test()
{
    rm -f ${dev}*.log
    # nvme format to clear disk
    nvme format /dev/${dev}
    # sequence write preconditon for 2 loops
    fio --ioengine=libaio --direct=1 --thread --norandommap --filename=/dev/$dev --name=seq_precdt --output=${dev}_seqprecdt.log --rw=write \
    --bs=128k --numjobs=1 --iodepth=128 --loops=2
    # random write precondition for 6 hours
    fio --ioengine=libaio --direct=1 --thread --norandommap --filename=/dev/$dev --name=rand_precdt --output=${dev}_randprecdt.log --rw=randwrite \
    --bs=4k --numjobs=4 --iodepth=128 --ramp_time=60 --runtime=21600 --time_based --group_reporting
    # fio test with JDEC219 model
    fio --direct=1 --thread --norandommap --filename=/dev/$dev --name=${dev}_jdec219 --output=${dev}.log --rw=randrw --randrepeat=0 --rwmixread=40 \
    --rwmixwrite=60 --bssplit=512/4:1024/1:1536/1:2048/1:2560/1:3072/1:3584/1:4k/67:8k/10:16k/7:32k/3:64k/3 --random_distribution=zoned:50/5:30/15:20/80 \
    --group_reporting=1 --runtime=$runtime --time_based --numjobs=4 --iodepth=64 --blockalign=4k --random_generator=tausworthe64 --ioengine=libaio
}

if [ $# -eq 0 ];then
    usage
fi

if ${IS_JDEC219_STRESS};then
    jdec219_fio_test
fi
