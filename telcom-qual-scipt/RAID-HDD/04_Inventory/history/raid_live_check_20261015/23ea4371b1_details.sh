#!/bin/bash
set -u
date --iso-8601=seconds
printf '\nBACKGROUND_PYTHON\n'
python3 - <<'PY'
import glob, os
for item in glob.glob('/proc/[0-9]*/comm'):
    try:
        comm = open(item).read().strip()
        if comm.startswith('python'):
            args = open(item.replace('/comm','/cmdline'),'rb').read().split(b'\0')
            print(item.split('/')[2], [os.path.basename(a.decode(errors='replace')) for a in args[:2]])
    except (OSError, ProcessLookupError):
        pass
PY
printf '\nCONTROLLERS\n'
cli=$(command -v ps3cli || true)
if [ -z "$cli" ]; then
    cli=$(find /opt /usr/local /root -maxdepth 4 -type f -name ps3cli -print -quit 2>/dev/null)
fi
printf 'CLI=%s\n' "$cli"
if [ -n "$cli" ]; then
    timeout 12 "$cli" /call show
    timeout 12 "$cli" /call/vall show
    timeout 12 "$cli" /call/eall/sall show
fi
printf '\nSAVED_TEST_STATUS\n'
for root in /root/hdd_vd_perf /root/ps3cli_erase_only_20261014_0900 /root/ps3cli_item10_os_85_20261014 /root/ps3cli_item09_spare_85_20261014_1053; do
    if [ -d "$root" ]; then
        find "$root" -maxdepth 3 -type f \( -iname '*exit*' -o -iname '*finish*' -o -iname '*result*' -o -iname '*status*' -o -iname '*summary*' -o -name 'launch_full.log' \) -printf '%TY-%Tm-%TdT%TH:%TM:%TS %s %p\n' | head -n 45
    fi
done
if [ -f /root/hdd_vd_perf/launch_full.log ]; then
    printf '\nPERF_LAUNCH_TAIL\n'
    tail -n 45 /root/hdd_vd_perf/launch_full.log
    printf '\nPERF_RESULT_FILES\n'
    find /root/hdd_vd_perf/hdd_fio_20261014_165019 -maxdepth 2 -type f -printf '%s %p\n' | tail -n 20
fi
