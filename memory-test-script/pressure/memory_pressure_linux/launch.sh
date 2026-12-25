#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
if [[ $# -lt 2 || ! "$1" =~ ^(memtester|eccmem|stressapptest)$ || ! "$2" =~ ^(smoke|formal|highfreq)$ ]]; then
    echo 'Usage: bash launch.sh <memtester|eccmem|stressapptest> <smoke|formal|highfreq> [--bios-configured] [--memtester-cpu-basis=logical|physical]'
    exit 2
fi
command -v tmux >/dev/null || { echo 'BLOCKED: tmux is not installed'; exit 2; }
if [[ -f SHA256SUMS ]]; then
    sha256sum --check --quiet SHA256SUMS || { echo 'BLOCKED: execution package checksum mismatch'; exit 2; }
fi
case_name=$1
mode=$2
shift 2
if [[ "$mode" = highfreq && "$case_name" != stressapptest ]]; then
    echo 'highfreq is only supported for stressapptest'
    exit 2
fi
for option in "$@"; do
    case "$option" in
        --bios-configured) ;;
        --memtester-cpu-basis=logical|--memtester-cpu-basis=physical)
            [[ "$case_name" = memtester ]] || { echo 'CPU basis is only supported for memtester'; exit 2; }
            ;;
        *) echo "Unknown option: $option"; exit 2 ;;
    esac
done
umask 077
mkdir -p launcher_logs
python_bin=${PYTHON_BIN:-python3}
if [[ -z ${PYTHON_BIN:-} && -x "$PWD/.venv/bin/python3" ]]; then python_bin="$PWD/.venv/bin/python3"; fi
session="memory_${case_name}_$(date +%Y%m%d_%H%M%S)"
printf -v invocation '%q ' "$python_bin" -u memory_suite.py run --case "$case_name" --mode "$mode" "$@"
printf -v command 'cd %q && exec %s> %q 2>&1' "$PWD" "$invocation" "$PWD/launcher_logs/$session.log"
# A dedicated server inherits this invocation's environment (including IPMI_PASSWORD)
# without placing credentials in tmux command arguments or relying on an old server.
tmux -L "$session" new-session -d -s "$session" "$command"
echo "Session: $session"
echo "Attach: tmux -L $session attach -t $session"
echo "Launcher log: $PWD/launcher_logs/$session.log"
echo 'Dispatch only. Check the launcher log and results/*/usage.jsonl to confirm the actual test is running.'
