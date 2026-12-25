#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
task=/root/ctyun_reboot_10i_85_20261030_170745
formal=$task/formal_500_20261030_173200
smoke_archive=/home/root/202511261_smoke_20261030_172100
mkdir -p "$formal"
printf 'FORMAL_LOOP=500\nPOWER=reboot\nDISK=all\nTARGET_SYSTEM_SN=202511261\nTARGET_CARDS=c1:10i:P02010060AS19382,c3:18i:P02010050AS16100\nCOMMAND=./ctyun_cycle_launch.sh --power=reboot --loop=500 --flag=run --disk=all\n' > "$formal/manifest.txt"
[[ "$(dmidecode -s system-serial-number)" == "202511261" ]] || { echo STOP_WRONG_SYSTEM; exit 41; }
ps -eo comm | awk '$1 ~ /^(fio|ctyun_cycle_launch|badblocks|memtester|stressapptest)$/ {print; found=1} END {exit !found}' && { echo STOP_ACTIVE_WORKLOAD; exit 42; } || true
[[ "$(pgrep -xc fio || true)" == 0 ]] || { echo STOP_FIO_ACTIVE; exit 43; }
c1=$(ps3cli /c1 /e0 /sall show)
c3=$(ps3cli /c3 /e0 /sall show)
j1=$(printf '%s\n' "$c1" | grep -Ec '\|[[:space:]]*JBOD[[:space:]]*\|' || true)
j3=$(printf '%s\n' "$c3" | grep -Ec '\|[[:space:]]*JBOD[[:space:]]*\|' || true)
echo "C1_JBOD=$j1 C3_JBOD=$j3"
[[ "$j1" == 8 && "$j3" == 4 ]] || { echo STOP_JBOD_COUNTS; exit 44; }
data_count=$(lsblk -dn -o NAME,MODEL | awk '$2=="WUH722020CLE604"{n++}END{print n+0}')
echo "DATA_DEVICE_COUNT=$data_count"
[[ "$data_count" == 12 ]] || { echo STOP_DATA_DEVICE_COUNT; exit 45; }
[[ "$(findmnt -no SOURCE /)" == "/dev/mapper/ctyunos-root" ]] || { echo STOP_OS_ROOT; exit 46; }
[[ -d /home/root/202511261/cycle_test ]] || { echo STOP_SMOKE_DIR_MISSING; exit 47; }
[[ ! -e "$smoke_archive" ]] || { echo STOP_SMOKE_ARCHIVE_EXISTS; exit 48; }
mv /home/root/202511261 "$smoke_archive"
[[ ! -e /home/root/202511261 ]] || { echo STOP_OLD_SERIAL_DIR_REMAINS; exit 49; }
cat > "$formal/worker.sh" <<'WORKER'
#!/bin/bash
set +e
log=/root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/worker.log
exec > "$log" 2>&1
printf 'START=%s\n' "$(date -Is)"
printf '%s\n' 'COMMAND=./ctyun_cycle_launch.sh --power=reboot --loop=500 --flag=run --disk=all'
cd /root/ctyun_reboot_script_v1.8/x86_64 || exit 62
./ctyun_cycle_launch.sh --power=reboot --loop=500 --flag=run --disk=all
rc=$?
printf 'EXIT_CODE=%s\nFINISH=%s\n' "$rc" "$(date -Is)"
printf '%s\n' "$rc" > /root/ctyun_reboot_10i_85_20261030_170745/formal_500_20261030_173200/exit_code.txt
exit "$rc"
WORKER
chmod 700 "$formal/worker.sh"
printf 'LAUNCH_TIME=%s\n' "$(date -Is)"
printf 'TMUX_COMMAND=tmux new-session -d -s reboot_500_20261030 %s/worker.sh\n' "$formal"
tmux new-session -d -s reboot_500_20261030 "$formal/worker.sh"
sleep 3
tmux list-sessions
printf 'CYCLE_PROCESS_COUNT='; pgrep -fc '[c]tyun_cycle_launch.sh'
printf 'FIO_PROCESS_COUNT='; pgrep -xc fio
stat -c 'WORKER_LOG_BYTES=%s' "$formal/worker.log"
tail -30 "$formal/worker.log"