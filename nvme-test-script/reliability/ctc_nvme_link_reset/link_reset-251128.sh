#!/bin/bash
cur_dir=$(cd "$(dirname "$0")";pwd)
TIME=`date +"%Y%m%d_%H%M%S"`
Cur_Dir=$cur_dir/$TIME-individual_power
#echo 1 >/sys/module/pciehp/parameters/modepciehp_poll_mode
if [ $# -ne 1 ];then
	echo "$0 test_count"
	exit 1
fi
mkdir -p $Cur_Dir/{powerdown,poweron}
test_qty=$1
#
read -p "Which rate is the nvme ssd? Gen3/Gen4/G5/Gen6?The input vaule must be [3/4/5/6] " nvmeRate
read -p "Which rate is the backplane of nvme ssd? Gen3/Gen4/G5/Gen6?The input vaule must be [3/4/5/6] " bpRate
Bus_group=(`lspci |grep -i non-v|awk '{print $1}'`)
for Bus_No in ${Bus_group[*]};do
	lspci -s $Bus_No -vvv |grep Slot:|awk '{print$3}' >>$Cur_Dir/slot_group.txt
	lspci -s $Bus_No -vvv  >>$Cur_Dir/lspci_before.txt
	lspci -vvv -s "$Bus_No" | grep -i -E "cesta|uesta|LnkSta:"  >>$Cur_Dir/lspciinfo_before.txt
done
#
allnvme=(`lsblk -anp |awk '$6=="disk"{print$1}'|grep nvme`)
sysnvme=`lsblk -aPpo NAME,MOUNTPOINT | awk -F '"|:' '/MOUNTPOINT="\/\w*?|\[\w*?"/{print$2}'|grep nvme|sed s'/..$//g'|sort|uniq`
test_group=(${allnvme[@]/$sysnvme})
#
for Disk in "${test_group[@]}";do
	smartctl -a $Disk >>$Cur_Dir/smart_before.log
done
#
collect_sys_messages() {
	local dst="$1"
	if [ -f /var/log/messages ]; then
		cat /var/log/messages > "$dst"
	elif [ -f /var/log/syslog ]; then
		cat /var/log/syslog > "$dst"
	elif command -v journalctl >/dev/null 2>&1; then
		journalctl -b --no-pager > "$dst" 2>&1 || true
	else
		: > "$dst"
	fi
}

dmesg >$Cur_Dir/dmesg_before.log
collect_sys_messages "$Cur_Dir/messages_before.log"
ipmitool sel elist >$Cur_Dir/bmc_before.log

for Disk in "${test_group[@]}";do
	disknum=`echo $Disk |awk -F [\/\] '{print$3}'|sed s'/n1//g'`
	mkdir -p $Cur_Dir/FIO/$disknum
done

for ((i=0;i<$test_qty;i++));do
	for Disk in "${test_group[@]}";do
		disknum=`echo $Disk |awk -F [\/\] '{print$3}'|sed s'/n1//g'`
		File=$Cur_Dir/FIO/$disknum
		fio --name=powerdown"$i" --numjobs=1 --filename=$Disk --bs=128k --iodepth=128 --rw=rw --rwmixread=70 --ioengine=libaio \
		--direct=1 --norandommap --randrepeat=0 --group_reporting  --output=$File/powerdown"$i".log &
	done
	sleep 30
	nvme list >$Cur_Dir/powerdown/nvmelist_before"$i".log
	for Bus_No in ${Bus_group[*]};do
		lspci -s $Bus_No -vvv  >>$Cur_Dir/powerdown/lspci_before"$i".txt
		lspci -vvv -s "$Bus_No" | grep -i -E "cesta|uesta|LnkSta:"  >>$Cur_Dir/powerdown/lspciinfo_before"$i".txt
	done

	while read line;do
		echo 0 >/sys/bus/pci/slots/$line/power
	done <$Cur_Dir/slot_group.txt
	sleep 60
	nvme list >$Cur_Dir/powerdown/nvmelist_after"$i".log
	for Bus_No in ${Bus_group[*]};do
		lspci -s $Bus_No -vvv  >>$Cur_Dir/powerdown/lspci_after"$i".txt
		lspci -vvv -s "$Bus_No" | grep -i -E "cesta|uesta|LnkSta:"  >>$Cur_Dir/powerdown/lspciinfo_after"$i".txt
	done

	while read line;do
		echo 1 >/sys/bus/pci/slots/$line/power
	done <$Cur_Dir/slot_group.txt
	sleep 30


	for Bus_No in ${Bus_group[*]};do
		if [ "$Bus_No" != "04:00.0" ];then
			width=`lspci -s "$Bus_No" -vvvv|grep -i 'lnksta:'|awk -F "," '{print $2}'|sed 's/^ Width//g'|awk '{print$1}'`
                        #lnkCap=`lspci -s "$Bus_No" -vvvv|grep -i 'lnkcap:'|awk -F "," '{print $2}'|awk -F " " '{print $2}'`
			lnkSta=`lspci -s "$Bus_No" -vvvv|grep -i 'lnksta:'|awk -F "," '{print $1}'|awk -F " " '{print $3}'`
			lspci -s "$Bus_No" -vvv  >>$Cur_Dir/poweron/lspci_"$i".txt
			lspci -vvv -s "$Bus_No" | grep -i -E "cesta|uesta|LnkSta:"  >>$Cur_Dir/poweron/lspciinfo_"$i".txt
             
			if [ "$width" != "x4" ];then
				echo -e "\033[31m test Bus No:$Bus_No lane drop from x4->$width please replace it\033[0m" |tee -a $cur_dir/error_log 
				exit
			fi
                        if [[ $nvmeRate == 3 ]] && [[ $bpRate == 3 ]]  ;then
                                if [ $lnkSta != "8GT/s" ];then
                                        echo -e "\033[31m test Bus No:$Bus_No speed drop from 8GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                        exit 1
                                fi
			elif [[ $nvmeRate == 3 ]] && [[ $bpRate == 4 ]]  ;then
				if [ $lnkSta != "8GT/s" ];then 
					echo -e "\033[31m test Bus No:$Bus_No speed drop from 8GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
					exit 1
				fi
                        elif [[ $nvmerate == 4 ]] && [[ $bpRate == 4 ]];then
                                if [ $lnkSta != "16GT/s" ];then
                                        echo -e "\033[31m test Bus No:$Bus_No speed drop from 16GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                        exit 1
                                fi
                        elif [[ $nvmerate == 4 ]] && [[ $bpRate == 5 ]];then
				if [ $lnkSta != "16GT/s" ];then
			        	echo -e "\033[31m test Bus No:$Bus_No speed drop from 16GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                	exit 1
				fi
			elif [[ $nvmerate == 5 ]] && [[ $bpRate == 4 ]];then
				if [ $lnkSta != "16GT/s" ];then
                                        echo -e "\033[31m test Bus No:$Bus_No speed drop from 16GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                        exit 1
                                fi
                        elif [[ $nvmerate == 5 ]] && [[ $bpRate == 5 ]];then
                                if [ $lnkSta != "32GT/s" ];then
                                        echo -e "\033[31m test Bus No:$Bus_No speed drop from 32GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                        exit 1
                                fi
                        elif [[ $nvmerate == 6 ]] && [[ $bpRate == 5 ]];then
                                if [ $lnkSta != "32GT/s" ];then
                                        echo -e "\033[31m test Bus No:$Bus_No speed drop from 32GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                        exit 1
                                fi
             		elif [[ $nvmerate == 6 ]] && [[ $bpRate == 6 ]];then
                                if [ $lnkSta != "64GT/s" ];then
                                        echo -e "\033[31m test Bus No:$Bus_No speed drop from 64GT/s->$lnkSta, please replace it\033[0m" |tee -a $cur_dir/error_log
                                        exit 1
                                fi
			fi
		fi
	done 
	nvme list >$Cur_Dir/poweron/nvmelist_"$i".log

	for Disk in "${test_group[@]}";do
		disknum=`echo $Disk |awk -F [\/\] '{print$3}'|sed s'/n1//g'`
		File=$Cur_Dir/FIO/$disknum
		fio --name=powerdon"$i" --numjobs=1 --filename=$Disk --bs=128k --iodepth=128 --rw=write  --time_base --runtime=300 --ioengine=libaio \
		--direct=1 --norandommap --randrepeat=0 --group_reporting --output=$File/poweron"$i".log &
	done
	sleep 30
	ps -x |grep fio|grep "/dev/nvme" >$Cur_Dir/poweron/fio_procee_"$i".log
	for Disk in "${test_group[@]}";do
		ps -x |grep fio|grep "$Disk"|grep -v grep
		if [ $? != 0 ];then
			echo -e "\033[31m $Disk fio test was abnormal,please check it!\033[0m" |tee -a $cur_dir/error_log 
			exit 
		fi
	done
	sleep 300
done

for Disk in "${test_group[@]}";do
	smartctl -a $Disk >>$Cur_Dir/smart_after.log
done

for Bus_No in ${Bus_group[*]};do
	lspci -s $Bus_No -vvv  >>$Cur_Dir/lspci_after.txt
	lspci -vvv -s "$Bus_No" | grep -i -E "cesta|uesta|LnkSta:"  >>$Cur_Dir/lspciinfo_after.txt
done

dmesg >$Cur_Dir/dmesg_after.log
collect_sys_messages "$Cur_Dir/messages_after.log"
ipmitool sel elist >$Cur_Dir/bmc_after.log
diff $Cur_Dir/dmesg_after.log $Cur_Dir/dmesg_before.log >$Cur_Dir/dmesg_diff.log
diff $Cur_Dir/smart_after.log $Cur_Dir/smart_before.log >$Cur_Dir/smart_diff.log
diff $Cur_Dir/bmc_after.log $Cur_Dir/bmc_before.log >$Cur_Dir/bmc_diff.log
diff $Cur_Dir/messages_after.log $Cur_Dir/messages_before.log >$Cur_Dir/messages_diff.log
