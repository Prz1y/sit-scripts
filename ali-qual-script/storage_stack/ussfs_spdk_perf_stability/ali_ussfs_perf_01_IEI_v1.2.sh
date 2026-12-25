#!/bin/bash
#****************************************************************#
# Create Date: 2024.01.23
# Create Author: Wanglh,Kerry
# Version: 1.1
#change info: 1.adapt aliResultParseTerse tool 
#***************************************************************#

# 被测盘片盘符
DEV=$1
BDF=$2
SPDK_URL=$3
fio_URL=$4
TIME=900
ramp_time=180

#example：./ali_ussfs_perf_01_IEI_v1.1.sh nvme0n1 0000.ca.00.0  /home  /usr   

if [ -z "${DEV}" ];then
        echo "Warning: Disk ${DEV} not found."
        exit 1
fi

mkdir "$DEV"
mkdir ./"$DEV"/"$DEV"_log
mkdir ./"$DEV"/"$DEV"_data

#Save System Information
dmidecode | grep "System Information" -A9 | egrep "Manufacturer|Product|Serial" > ./"$DEV"/"$DEV"_log/server_info.log
lscpu > ./"$DEV"/"$DEV"_log/cpu_info.log
dmidecode -t memory > ./"$DEV"/"$DEV"_log/memory_info.log
uname -a > ./"$DEV"/"$DEV"_log/os_info.log

#Save SSD Information
lspci | grep -i non > ./"$DEV"/"$DEV"_log/lspci_info.log
nvme id-ctrl /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_id_ctrl_info.log
nvme id-ns /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_id_ns_info.log
nvme smart-log /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_info_before.log
nvme intel smart-log-add /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_add_info_before.log

#格式化盘
nvme format /dev/${DEV} -s 1

#进入用户态
cd ${SPDK_URL}/spdk/                     #请根据实际路径修改
./scripts/setup.sh
wait
cd -


#************************Sequential write Precondition*************************#
echo "3 loops sequential write predonditon"
date
#fio --name=Precondition_write --filename=/dev/$DEV --ioengine=libaio --direct=1 --thread=1 --numjobs=1 --iodepth=128 --rw=write --bs=128k --loops=3 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 >> "$DEV"_seq_wr_precondition.log

LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --direct=1 --thread --norandommap  --name=init_seq --output="$DEV"_seq_wr_precondition.log --rw=write --bs=128k --numjobs=1 --iodepth=128 --loops=3 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 
    let pre_write_time=$pre_write_time+1




########################顺序写汇总#############################################################


for bs in 1024k 512k 256k 128k 64k 32k 16k 8k 4k
do
   echo "$bs One thread sequential write/read/rw test"
   date
   for rw in write
   do
   	for jobs in 1
   	do
   		for queue_depth in 1 2 4 8 16 32 64 128
   		do
   			job_name="${bs}B_seq_WR_${jobs}job_QD${queue_depth}"
   			echo "$job_name"
   			
   			LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --stonewall --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=${rw} --bs=${bs}  --group_reporting --size=100% --log_avg_msec=1000 --bwavgtime=1000 --minimal --output=${DEV}_${job_name}_data.log
   		done
   	done
   done
done
   
########################顺序读汇总#############################################################
 
 
for bs in 1024k 512k 256k 128k 64k 32k 16k 8k 4k
do
   echo "$bs One thread sequential write/read/rw test"
   date
   for rw in read 
   do
   	for jobs in 1
   	do
   		for queue_depth in 1 2 4 8 16 32 64 128
   		do
   			job_name="${bs}B_seq_RD_${jobs}job_QD${queue_depth}"
   			echo "$job_name"
   			
   			LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --stonewall --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=${rw} --bs=${bs}  --size=100% --log_avg_msec=1000 --bwavgtime=1000 --minimal --output=${DEV}_${job_name}_data.log
   		done
   	done
   done
   
  
   
########################混合写汇总#############################################################  
      
   
   for rwmix in 70 50 
   do
   	for jobs in 1
   	do
   		for queue_depth in 1 2 4 8 16 32 64 128
   		do
   			job_name="${bs}B_seq_mix_${rwmix}_1job_QD${queue_depth}"
   			echo "$job_name"
   			
   			LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --stonewall --group_reporting --name=--name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rwmixread=${rwmix} --rw=rw --bs=${bs}  --size=100% --log_avg_msec=1000 --bwavgtime=1000 --minimal --output=${DEV}_${job_name}_data.log
   		done
   	done
   done
done


########################################################################################################


#************************Random write Precondition*************************#

echo "random write predonditon"
date

LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread=1 --direct=1 --group_reporting --name=mytest --ramp_time=${ramp_time} --runtime=8h --time_based --numjobs=1 --iodepth=128  --rw=randwrite --bs=4k --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 --output="$DEV"_random_wr_precondition.log









########################随机读写汇总#############################################################

 
 

for bs in 4k 8k 16k 32k 64k 128k 256k 512k 1024k
do

   for rw in randwrite 
   do
	   for jobs in 4 8
	   do
		   for queue_depth in 8 16
		   do
			   job_name="${bs}B_random_WR_${jobs}job_QD${queue_depth}"
			   echo "$job_name"
			
			   LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=${rw} --bs=${bs} --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 --minimal --output=${DEV}_${job_name}_data.log
		   done
	   done
   done
   
   
   for rw in randwrite
   do
	   for jobs in 1
	   do
		   for queue_depth in 1 2 4 8 16 32 64 128
		   do
			   job_name="${bs}B_random_WR_${jobs}job_QD${queue_depth}"
			   echo "$job_name"
			
			   LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=${rw} --bs=${bs} --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999  --minimal --output=${DEV}_${job_name}_data.log
		   done
	   done
   done
   
   
   
   for rw in randread
   do
	   for jobs in 1
	   do
		   for queue_depth in 1 2 4 8 16 32 64 128
		   do
			   job_name="${bs}B_random_RD_${jobs}job_QD${queue_depth}"
			   echo "$job_name"
			
			   LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=${rw} --bs=${bs} --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999  --minimal --output=${DEV}_${job_name}_data.log
		   done
	   done
   done
   
   
   
   for rw in randread
   do
	   for jobs in 4 8
	   do
		   for queue_depth in 8 16 32 64 
		   do
			   job_name="${bs}B_random_RD_${jobs}job_QD${queue_depth}"
			   echo "$job_name"
			
			   LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=${rw} --bs=${bs} --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999  --minimal --output=${DEV}_${job_name}_data.log
		   done
	   done
   done
   
 ########################随机混合读写汇总#############################################################  
  
   
   for rwmix in 70 17 
   do
	   for jobs in 1
	   do
		   for queue_depth in 1 2 4 8 16 32 64 128
		   do
			   job_name="${bs}B_random_mix_${rwmix}_${jobs}job_${queue_depth}QD"
			   echo "$job_name"
			
			   LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=randrw --bs=${bs} --rwmixread=${rwmix} --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 --minimal --output=${DEV}_${job_name}_data.log
		   done
	   done
   done
   

   for rwmix in 70 30 
   do
	   for jobs in 4 8
	   do
		   for queue_depth in 8 16 32
		   do
			    job_name="${bs}_random_mix_${rwmix}_${jobs}job_${queue_depth}QD"
			    echo "$job_name"
			
			    LD_PRELOAD=${SPDK_URL}/spdk/examples/nvme/fio_plugin/fio_plugin ${fio_URL}/fio/fio --filename="trtype=PCIe traddr=${BDF} ns=1"  --ioengine=spdk --randrepeat=0 --norandommap --thread --direct=1 --group_reporting --name=${job_name} --ramp_time=${ramp_time} --runtime=$TIME --time_based --numjobs=${jobs} --iodepth=${queue_depth}  --rw=randrw --bs=${bs} --rwmixread=${rwmix} --time_based=1 --size=100% --group_reporting --log_avg_msec=1000 --bwavgtime=1000 --percentile_list=1:5:10:20:30:40:50:60:70:80:90:95:99:99.5:99.9:99.95:99.99:99.999:99.9999:99.99999 --minimal --output=${DEV}_${job_name}_data.log
		    done
	    done
   done


done



#进入内核态
cd /home/spdk/
./scripts/setup.sh reset
wait
cd -


nvme smart-log /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_info_after.log
nvme intel smart-log-add /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_smart_add_info_after.log
nvme error-log /dev/$DEV > ./"$DEV"/"$DEV"_log/"$DEV"_error_log_after.log

#################数据工具使用##############################################################################
#python aliResultParseTerse.py -t p -i bw -f "$DEV"_seq_write_data.log -r "$DEV"_seq_write_data_op.csv
#python aliResultParseTerse.py -t p -i bw -f "$DEV"_seq_read_data.log -r "$DEV"_seq_read_data_op.csv
#python aliResultParseTerse.py -t p -i iops -f "$DEV"_random_write_data.log -r "$DEV"_random_write_data_op.csv
#python aliResultParseTerse.py -t p -i iops -f "$DEV"_random_read_data.log -r "$DEV"_random_read_data_op.csv
#python aliResultParseTerse.py -t mix -i bw -f "$DEV"_seq_mix_data.log -r "$DEV"_seq_mix_data_op.csv

mv "$DEV"_*.log ./"$DEV"/"$DEV"_log
#mv "$DEV"_*.csv ./"$DEV"/"$DEV"_data

date
echo "test done"