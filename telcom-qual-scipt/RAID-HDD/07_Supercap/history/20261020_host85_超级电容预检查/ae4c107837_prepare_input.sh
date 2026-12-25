#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
control=/root/raid10i_supercap_20261020
data=/home/raid10i_supercap_20261020/cardA
if [[ ${1:-} != worker ]]; then
  [[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
  [[ ! -e "$data/in_1" ]] || { echo INPUT_ALREADY_EXISTS_VERIFY_BEFORE_REUSE; exit 44; }
  tmux new-session -d -s sc_input_20261020 "bash $control/prepare_input.sh worker"
  tmux list-panes -t sc_input_20261020 -F '#{pane_pid} #{pane_current_command}'
  exit
fi
mkdir -p "$data" "$control/input"
exec > "$control/input/terminal.txt" 2>&1
trap 'printf "%s\n" "$?" > /root/raid10i_supercap_20261020/input/exit.txt' EXIT
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
available=$(df -B1 --output=avail "$data" | tail -n 1)
[[ "$available" -gt 21474836480 ]] || exit 45
printf '[%s] [root@localhost ~]# dd if=/dev/urandom of=%s/in_1 bs=1M count=16384 iflag=fullblock conv=excl,fsync status=progress\n' "$(date -Is)" "$data"
dd if=/dev/urandom of="$data/in_1" bs=1M count=16384 iflag=fullblock conv=excl,fsync status=progress
printf 'EXIT_CODE=0\n'
printf '\n[%s] [root@localhost ~]# stat -c %%s %s/in_1\n' "$(date -Is)" "$data"
size=$(stat -c %s "$data/in_1")
printf '%s\n' "$size"
[[ "$size" == 17179869184 ]] || exit 46
printf '\n[%s] [root@localhost ~]# md5sum %s/in_1\n' "$(date -Is)" "$data"
md5sum "$data/in_1" | tee "$control/input/in_1.md5"
date -Is > "$control/input/completed_at.txt"
echo INPUT_16GIB_PREPARED
