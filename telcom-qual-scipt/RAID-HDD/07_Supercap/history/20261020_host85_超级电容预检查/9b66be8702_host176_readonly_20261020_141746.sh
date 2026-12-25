set -u
export LC_ALL=C
date -Is
printf '\nSYSTEM_SERIAL\n'
dmidecode -s system-serial-number
printf '\nUPTIME\n'
uptime
printf '\nACTIVE_TEST_PROCESSES\n'
ps -eo pid,ppid,etimes,comm,args | awk '$4 ~ /^(fio|dd|badblocks|memtester|stressapptest|ps3cli|stress-ng|vdbench)$/ {print;found=1} END{if(!found)print "NONE"}'
printf '\nTMUX_SESSIONS\n'
tmux ls 2>&1 || true
printf '\nTMUX_PANES\n'
tmux list-panes -a -F '#{session_name} #{pane_pid} #{pane_current_command} #{pane_dead}' 2>&1 || true
if ps -eo comm | awk '$1 ~ /^(fio|dd|badblocks|memtester|stressapptest|stress-ng|vdbench)$/ {found=1} END{exit !found}'; then
  echo ACTIVE_WORKLOAD_STOP_PRECHECK
  exit 0
fi
printf '\nCONTROLLER_STATUS\n'
ps3cli /call show
printf '\nSUPERCAP_STATUS\n'
ps3cli /c1 /bbu show all
printf '\nBACKGROUND_OPERATIONS\n'
for op in init bgi cc; do ps3cli /c1 /vall show "$op"; done
ps3cli /c1 show patrolread
