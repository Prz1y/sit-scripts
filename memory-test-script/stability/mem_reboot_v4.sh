#!/bin/bash
#****************************************************************#
# ScriptName: mem_reboot_v4.sh
# Author: Edison Yun
# Create Date: 2026-7
# Modify Author:
# Modify Date: 
#***************************************************************#
timestamp=$(date "+%y-%m-%d %H:%M:%S")
NTDIR=`date +%Y%m%d%H%M%S`
memtotal=$(cat  /proc/meminfo |awk '/MemTotal/ {print $2}')
memsize=$(echo "$memtotal*0.9/1024/1024"|bc)
#memsize=10

function TitleMsg (){
    TEXT=$1;echo -ne "\033[1;44;37m$TEXT\033[0m\n"
}
function ShowRed (){
    TEXT=$1;echo -ne "\033[31m$TEXT\033[0m\n"
}
function ShowGreen (){
    TEXT=$1;echo -ne "\033[32m$TEXT\033[0m\n"   
}

function CycleCounter(){
   if [ ! -s count ];then
      echo '0' > count
   fi
   count=$(cat ./count)
   ((count++))
   echo ${count} > count
}

function EnvSetting(){
   #Start a multi-user interface
   systemctl set-default multi-user.target
   sed -i 's/--noclear/-a root/g' /etc/systemd/system/getty.target.wants/getty@tty1.service
   cp /etc/systemd/system/getty.target.wants/getty@tty1.service /etc/systemd/system
   agetty -a root 3
   aetty -n 3
}

function MemScan(){
   TitleMsg "------------------------$timestamp reboot Cycle $count Times ---------------------"
   free -h 
}

function CPUStress()
{
   corenum=`lscpu |awk '/Core\(s\)/ {print $4}'`
   if [ `expr $count % 50` -eq 0 ];then
    TitleMsg "-------------$timestamp reboot Cycle $count Times ,testing,  30Min-------------" |tee -a memtest.log
      timeout 30m nohup memtester ${memsize}G >>memtest.log 2>&1
      # stress --cpu $corenum --io 4 --vm 2 --vm-bytes 128M --timeout 1800s |tee -a cpu_stress.log
   else
    TitleMsg "-------------$timestamp reboot Cycle $count Times ,testing,  5Min---------------------"   |tee -a memtest.log  
      timeout 5m nohup memtester ${memsize}G >>memtest.log 2>&1
     # stress --cpu $corenum --io 4 --vm 2 --vm-bytes 128M --timeout 300s |tee -a cpu_stress.log
   fi
}

function RebootMain(){

   if [ ! -s envlog ];then
      locpath=$(pwd)
      echo "cd $locpath" >> /root/.bash_profile
      echo "./mem_reboot_v4.sh" >> /root/.bash_profile 
#      EnvSetting
	  #clean sel
	  ipmitool sel clear 
	  #clean dmesg
	  dmesg -c 2> /dev/null
	  #cleanmessages
	  if [ -f /var/log/messages ]; then
	      > /var/log/messages
	  elif [ -f /var/log/syslog ]; then
	      > /var/log/syslog
	  fi
      echo "setup ok!" |tee -a envlog  
      rm -rf count

      init 6 
   fi
   CycleCounter
   #Set 500 laps test
   #if [[ $count -le 250 ]];then 
    if [[ $count -le 3 ]];then
      CPUStress
      MemScan |tee -a mem_reboot.log
      sleep 20
	  sync
      #ipmitool power cycle
      reboot
   else
	  #clean setup
	  grep "mem_reboot" /root/.bash_profile > /dev/null
	  if [[ $? -eq 0 ]];then
	     tac /root/.bash_profile |sed '1,2d'|tac > tmp_profile
		 mv tmp_profile /root/.bash_profile
	  fi
	  #collect log
	  mkdir mem_reboot
	  ipmitool sel elist > mem_reboot/sel
	  dmesg > mem_reboot/dmesg
	  if [ -f /var/log/messages ]; then
	      cp /var/log/messages mem_reboot/
	  elif [ -f /var/log/syslog ]; then
	      cp /var/log/syslog mem_reboot/messages
	  elif command -v journalctl >/dev/null 2>&1; then
	      journalctl --no-pager > mem_reboot/messages 2>&1 || true
	  fi
          mv count mem_reboot/
          mv envlog mem_reboot/
          mv mem_reboot.log mem_reboot/ 
          mv memtest.log mem_reboot/	  
          mv mem_reboot/ mem_reboot_$NTDIR/
	  # compress logs for moc_reboot
	  #tar -zcvpf mem-dc-logs-ali.tar.gz * --exclude=mem_reboot_v2.1.sh \
	  #           --exclude=envlog \
	#			 --exclude=meminfo.py ;
	 TitleMsg "------------------------ reboot Cycles Test Done ---------------------"
   fi

}

RebootMain
