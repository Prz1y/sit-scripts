#!/bin/bash -e

if [ $# -ne 1 ];then
	echo "usage: $0 nvmeDevName"
	echo "usage: $0 nvme0n1"
	exit 1
fi

devName=$1

busID=`ls -l /sys/class/block/$devName | awk -F'/' '{print $(NF-3)}'`
slotID=`lspci -s $busID -vvv -xxx | grep "Physical Slot:" | awk '{print $NF}'`

function clearLog() {
	echo "Clear dmesg."
	dmesg -C

	echo "Clear message."
	if [ -f /var/log/messages ]; then
		echo "" > /var/log/messages
	elif [ -f /var/log/syslog ]; then
		echo "" > /var/log/syslog
	fi

	echo "Clear SEL log."
	ipmitool sel clear
}

function getDevinfo() {
	echo "List nvme disk info."
	nvme list | grep ${devName}
	echo ""

	echo "Get nvme disk smart-log: $devName"
	nvme smart-log /dev/${devName}

	echo "Get nvme disk speed: $devName"
	lspci -s ${busID} -vvv | grep Speed | grep LnkSta
}

function eraseDisk() {
	echo "Security erase: ${devName}"
	nvme format /dev/${devName} -s 1
}

function killTask() {
	taskKEY=$1
	pkill $taskKEY
}

function prepare() {
	RW=$1
	BS=$2
	NJOBS=$3
	DEPTH=$4

	PARA="--rw=${RW} --bs=${BS} --numjobs=${NJOBS} --iodepth=${DEPTH} --ioengine=libaio"
	NAME="${devName}_${RW}_prepare"

	mkdir -p ${NAME}
	LOGNAME="${NAME}/${devName}_${RW}_prepare"
	LOGS="--write_bw_log=${LOGNAME} --write_iops_log=${LOGNAME} --write_lat_log=${LOGNAME} --per_job_logs=1 --log_avg_msec=1000"

	getDevinfo ${devName} > ${LOGNAME}_begin_info.log 2>&1 &

	./get_temp.sh ${devName} > ${LOGNAME}_temp.log 2>&1 &
	./get_speed.sh ${busID} > ${LOGNAME}_speed.log 2>&1 &

	echo "Disk Prepare: ${RW}-${BS}-${NJOBS}numjobs-${DEPTH}iodepth"
	fio ${PARA} --loop=2 --name=${NAME} --filename=/dev/${devName} --size=100% --direct=1 --group_reporting ${LOGS} | tee -a ${LOGNAME}.log

	killTask get_temp
	killTask get_speed

	getDevinfo ${devName} > ${LOGNAME}_end_info.log 2>&1 &
}

function fiotest() {
	RW=$1
	BS=$2
	NJOBS=$3
	DEPTH=$4
	RUNTIME=$5

	PARA1="--rw=${RW} --bs=${BS} --numjobs=${NJOBS} --iodepth=${DEPTH} --runtime=${RUNTIME}s --ioengine=libaio -thread --time_based --ramp_time=60s --rwmixread=70 --norandommap"
	PARA2="--rw=${RW} --bs=${BS} --numjobs=${NJOBS} --iodepth=${DEPTH} --runtime=${RUNTIME}s --ioengine=libaio -thread --time_based --ramp_time=60s --norandommap"
	NAME="${devName}_${RW}_${BS}"

	mkdir -p ${NAME}
	LOGNAME="${NAME}/${devName}_${RW}_${BS}"
	LOGS="--write_bw_log=${LOGNAME} --write_iops_log=${LOGNAME} --write_lat_log=${LOGNAME} --per_job_logs=1 --log_avg_msec=1000"

	getDevinfo ${devName} >> ${LOGNAME}_begin_info.log 2>&1 &

	./get_temp.sh ${devName} > ${LOGNAME}_temp.log 2>&1 &
	./get_speed.sh ${busID} > ${LOGNAME}_speed.log 2>&1 &

	echo "Fio runing: ${RW}-${BS}-${NJOBS}numjobs-${DEPTH}iodepth-${RUNTIME}s"
	if [[ "${RW}" == "randrw" ]];then
		fio ${PARA1} --name=${NAME} --filename=/dev/${devName} --size=100% --direct=1 --group_reporting ${LOGS} | tee -a ${LOGNAME}.log
	else
		fio ${PARA2} --name=${NAME} --filename=/dev/${devName} --size=100% --direct=1 --group_reporting ${LOGS} | tee -a ${LOGNAME}.log
	fi

	killTask get_temp
	killTask get_speed

	getDevinfo ${devName} > ${LOGNAME}_end_info.log 2>&1 &
}

clearLog
eraseDisk

prepare write 128k 1 256
sleep 120

fiotest read 128k 1 256 7200
sleep 120

fiotest write 128k 1 256 36000
sleep 120

prepare randwrite 4k 8 256
sleep 120

fiotest randread 4k 8 256 7200
sleep 120

fiotest randwrite 4k 4 64 36000
sleep 120

fiotest randrw 4k 4 64 7200
sleep 120

if [ -f /var/log/messages ]; then
	cp /var/log/messages messages.log
elif [ -f /var/log/syslog ]; then
	cp /var/log/syslog messages.log
elif command -v journalctl >/dev/null 2>&1; then
	journalctl -b --no-pager > messages.log 2>&1 || true
fi
dmesg -T > dmesg.log
ipmitool sel elist > sel.log
