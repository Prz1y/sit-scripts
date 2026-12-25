#!/bin/bash
set +e
python3 - <<'PY'
b=open('/dev/vcs1','rb').read()
rows,cols=48,128
print(f'TTY1_SCREEN={rows}x{cols}')
for i in range(rows):
    line=b[i*cols:(i+1)*cols].decode('latin1','replace')
    line=''.join(ch if 32<=ord(ch)<127 else ' ' for ch in line).rstrip()
    if line.strip(): print(f'{i+1:02d}: {line}')
PY