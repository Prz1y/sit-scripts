#!/bin/bash
set -u
export LC_ALL=C
printf 'OBSERVED_AT='; date -Is
printf '\nIDENTITY\n'
hostname
dmidecode -s system-serial-number
ip -4 -o addr show | awk '{print $2, $4}'
uptime
printf '\nCONTROLLERS\n'
ps3cli show
printf '\nC1_PD_ALL\n'
ps3cli /c1 /e0 /sall show
printf '\nC1_VD_ALL\n'
ps3cli /c1 /vall show
printf '\nC1_CTRL\n'
ps3cli /c1 show
printf '\nBG_TASKS\n'
ps3cli /c1 /vall show bgi
ps3cli /c1 /vall show cc
ps3cli /c1 /vall show init
ps3cli /c1 /e0 /sall show erase
ps3cli /c1 show patrolread
printf '\nOS_DISKS\n'
lsscsi
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,SERIAL
printf '\nMOUNTS\n'
mount | grep -vE 'cgroup|proc|sysfs|tmpfs|devpts|mqueue|hugetlbfs|tracefs|debugfs|bpf|configfs|pstore|securityfs|fusectl|systemd|selinuxfs|autofs|rpc_pipefs'
printf '\nSWAP\n'
cat /proc/swaps
printf '\nMD_LVM_DM\n'
ls -l /dev/md* 2>/dev/null
pvs 2>/dev/null; vgs 2>/dev/null; lvs 2>/dev/null
ls /dev/mapper/ 2>/dev/null
dmsetup ls 2>/dev/null
printf '\nOPEN_HOLDER_SAMPLE\n'
timeout 20 lsof -Fn 2>/dev/null | grep -E '^n/dev/sd[a-z]+' | sort -u | head
printf '\nPROCS\n'
ps -eo pid,stat,etime,cmd | grep -E 'fio|dd |badblocks|stress|ipmi_periodic|ipmi_poweron|tmux' | grep -v grep
printf '\nTMUX\n'
tmux ls 2>&1
printf '\nBMC_LAN\n'
ipmitool lan print 2>&1 | grep -E 'IP Address|MAC Address|Subnet' 
printf '\nSEL_INFO\n'
ipmitool sel info 2>&1
