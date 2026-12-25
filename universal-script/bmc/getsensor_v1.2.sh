#!/bin/bash
fileName=${1:-sensor}
echo -n "date," > ${fileName}.csv
ipmitool sdr elist|grep -E 'degrees|Watts|RPM'|awk -F '|' '{print $1}'|sed s/[[:space:]]//g|tr "\n" "," |sed 's/$ /\n/' >>${fileName}.csv
echo "start record sensor"| tee ${fileName}.log

while :
do
 d=$(date '+%Y%-m-%d %H:%M:%S')
 sensor=$(ipmitool sdr elist|grep -E 'degrees|Watts|RPM')
 echo "current time ===========$d==========get sensor..."| tee -a ${fileName}.log
 echo "$sensor"| tee -a ${fileName}.log
 echo -n -e "\n${d}," >> ${fileName}.csv
 echo "$sensor"|awk -F '|' '{print $5}'|tr -cd "[0-9\n]"|tr "\n" "," |sed 's/$ /\n/' >>${fileName}.csv 
 sleep 0.1
done
