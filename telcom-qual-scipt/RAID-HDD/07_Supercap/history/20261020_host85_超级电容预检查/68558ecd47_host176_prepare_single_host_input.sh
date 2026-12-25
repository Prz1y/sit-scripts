#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
[[ $(dmidecode -s system-serial-number) == QMR805KC0006A ]]
if pgrep -x fio; then exit 42; fi
if pgrep -x dd; then exit 43; fi
base=/root/raid10i_supercap_20261020
data=/home/raid10i_supercap_20261020/cardA/single_host
mkdir -p "$data" "$base/single_host"
[[ ! -e "$data/in_1" ]]
cat > "$base/single_host/prepare_input.sh" <<'SCRIPT'
#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_supercap_20261020/single_host
data=/home/raid10i_supercap_20261020/cardA/single_host
exec > >(tee "$base/input.txt") 2>&1
set -x
date -Is
dd if=/dev/urandom of="$data/in_1" bs=1M count=16384 iflag=fullblock conv=excl,fsync status=progress
stat -c '%n %s bytes' "$data/in_1"
md5sum "$data/in_1" | tee "$base/input.md5"
date -Is
SCRIPT
bash -n "$base/single_host/prepare_input.sh"
tmux new-session -d -s sc13_input_single_20261020 "bash $base/single_host/prepare_input.sh > $base/single_host/console.txt 2>&1; printf '%s\\n' \"\$?\" > $base/single_host/exit.txt"
tmux list-panes -t sc13_input_single_20261020 -F '#{session_name} #{pane_pid} #{pane_current_command}'
sleep 2
pgrep -ax dd
tail -c 600 "$base/single_host/console.txt"
