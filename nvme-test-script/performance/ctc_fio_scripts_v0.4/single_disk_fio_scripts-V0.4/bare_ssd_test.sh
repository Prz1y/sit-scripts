#!/bin/bash

if [[ $# -ne 1 ]];then
	echo "usage:$0 devname"
	echo "usage:$0 sdb"
	echo "usage:$0 nvme0n1"
	exit 1
fi

devname=$1
ssd_capacity_check()
{
    rotationRate=$(smartctl -i /dev/${devname} |awk -F":" '/Rotation Rate/{print $2}')
    if [[ -n $rotationRate ]];then
            if [[ $rotationRate =~ "Solid State Device" ]];then
               	diskCapDigit=$(smartctl -i $i |awk '/User Capacity/{print $(NF-1)}' |sed 's/\[//')
                diskCapUnit=$(smartctl -i $i |awk '/User Capacity/{print $NF}' |sed 's/\]//')
            fi
            if [[ -n $(echo "$diskCapDigit" |grep "\.") ]];then
                mdiskCapDigit=$(echo "$diskCapDigit" |sed -e 's/\0$//' -e 's/\0$//' -e 's/\.$//')
                diskCap=$mdiskCapDigit$diskCapUnit
            else
                diskCap=$diskCapDigit$diskCapUnit
            fi
		    echo -e "$diskCap" > ${devname}_sata_ssd_cap
    else
        rawdiskCap=$(nvme list -o json |grep -A9 ${devname} |awk -F":" '/PhysicalSize/{print $2}' |sed -e 's/,//' -e 's/"//g' -e 's/^\s*//')
		nvmeCapDigit=$(echo $(echo "scale=2;$rawdiskCap/1000/1000/1000/1000" |bc))
        if [[ -n $(echo "$nvmeCapDigit" |grep "\.") ]];then
            mnvmeCapDigit=$(echo "$nvmeCapDigit" |sed -e 's/\0$//' -e 's/\0$//' -e 's/\.$//')
            echo "$mnvmeCapDigit" > ${devname}_nvme_cap
        else
            echo "$nvmeCapDigit" > ${devname}_nvme_cap
        fi
    fi
}

ssd_capacity_check
#Sequence read/write test including bandwidth/read/write 
./disk_fio_test.sh -B -d ${devname}
sleep 30s

#Random read/write test including randread/randwrite,mixrw 
./disk_fio_test.sh -R -d ${devname}
sleep 30s
