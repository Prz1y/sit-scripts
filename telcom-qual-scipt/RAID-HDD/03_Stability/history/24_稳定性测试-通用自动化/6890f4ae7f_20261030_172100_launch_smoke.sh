#!/bin/bash
set -euo pipefail
task=/root/ctyun_reboot_10i_85_20261030_170745
smoke=$task/smoke_20261030_172100
mkdir -p "$smoke"
if tmux has-session -t reboot_smoke_20261030 2>/dev/null; then echo STOP_EXISTING_SMOKE_SESSION; exit 61; fi
cat > "$smoke/worker.sh" <<'WORKER'
#!/bin/bash
set +e
log=/root/ctyun_reboot_10i_85_20261030_170745/smoke_20261030_172100/worker.log
exec > "$log" 2>&1
printf 'START=%s\n' "$(date -Is)"
printf '%s\n' 'COMMAND=/root/ctyun_reboot_script_v1.8/x86_64/ctyun_cycle_launch.sh --power=reboot --loop=1 --flag=run --disk=all'
cd /root/ctyun_reboot_script_v1.8/x86_64 || exit 62
./ctyun_cycle_launch.sh --power=reboot --loop=1 --flag=run --disk=all
rc=$?
printf 'EXIT_CODE=%s\nFINISH=%s\n' "$rc" "$(date -Is)"
printf '%s\n' "$rc" > /root/ctyun_reboot_10i_85_20261030_170745/smoke_20261030_172100/exit_code.txt
exit "$rc"
WORKER
chmod 700 "$smoke/worker.sh"
printf 'LAUNCH_COMMAND=tmux new-session -d -s reboot_smoke_20261030 %s/worker.sh\n' "$smoke"
printf 'LAUNCH_TIME=%s\n' "$(date -Is)"
tmux new-session -d -s reboot_smoke_20261030 "$smoke/worker.sh"
sleep 2
tmux list-sessions
pgrep -af '[c]tyun_cycle_launch.sh|[w]orker.sh' || true
ls -l "$smoke/worker.log"
tail -30 "$smoke/worker.log"