set -u
export LC_ALL=C
date -Is
echo SYSTEM_SERIAL
dmidecode -s system-serial-number
echo ACTIVE_TEST_PROCESSES
if ps -eo pid,comm,args | awk '$2 ~ /^(fio|dd|badblocks|stressapptest|memtester|vdbench)$/ {print;found=1} END{exit !found}'; then
  echo STOP_ACTIVE_WORKLOAD
  exit 42
fi
echo TMUX_SESSIONS
tmux ls 2>&1 || true
echo 'COMMAND: ps3cli /call show'
ps3cli /call show
echo 'COMMAND: findmnt -rn -o SOURCE,TARGET'
findmnt -rn -o SOURCE,TARGET
echo 'COMMAND: lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN'
lsblk -b -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL,WWN
echo 'COMMAND: df -B1 /home /root'
df -B1 /home /root
