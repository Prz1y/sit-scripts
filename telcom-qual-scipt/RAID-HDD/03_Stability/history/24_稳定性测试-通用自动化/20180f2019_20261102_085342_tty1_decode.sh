#!/bin/bash
set +e
python3 - <<'PY'
import os, fcntl, struct
try:
    fd=os.open('/dev/tty1', os.O_RDONLY|os.O_NONBLOCK)
    winsz=fcntl.ioctl(fd,0x5413,b'\0'*8)
    rows,cols,x,y=struct.unpack('HHHH',winsz)
    os.close(fd)
    b=open('/dev/vcs1','rb').read()
    print(f'TTY1_SIZE={rows}x{cols} VCS_BYTES={len(b)}')
    for offset in (0,1):
        s=bytes(b[offset::2]).decode('latin1','replace')
        print(f'== CHAR_OFFSET_{offset} ==')
        for i in range(rows):
            line=s[i*cols:(i+1)*cols]
            line=''.join(ch if 32<=ord(ch)<127 else ' ' for ch in line).rstrip()
            if line.strip(): print(f'{i+1:02d}: {line}')
except Exception as e:
    print(type(e).__name__+': '+str(e))
PY