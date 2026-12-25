#!/bin/bash
set +e
export LC_ALL=C
printf 'CAPTURED_AT='; date -Is
printf '\n== LOGIN SHELL STATUS ==\n'; ps -p 3664 -o pid,ppid,comm,args,stat,tty,lstart 2>&1; readlink /proc/3664/fd/0 2>&1; readlink /proc/3664/fd/1 2>&1
printf '\n== CURRENT TTY1 SCREEN ==\n'
python3 - <<'PY'
import os, fcntl, struct
path='/dev/vcs1'
try:
    fd=os.open(path, os.O_RDONLY|os.O_NONBLOCK)
    b=os.read(fd, 20000)
    os.close(fd)
    chars=bytes(b[0::2]).decode('latin1','replace')
    lines=chars.splitlines()
    print('\n'.join(lines[-20:]))
except Exception as e:
    print(type(e).__name__+': '+str(e))
PY
printf '\n== COUNTER/LOG TIMES ==\n'; stat -c '%y %s %n' /home/root/202511261/cycle_test/loop_count.log /home/root/202511261/cycle_test/cycle_info.log 2>&1; cat /home/root/202511261/cycle_test/loop_count.log 2>&1