#!/bin/bash
# Pull test artifacts from SUT to the laptop dir (run inside WSL):
#   - test59/logs/*.csv   (bmc + nvme samplers)
#   - newest ssj director.log anywhere in the kit (level timeline)
: "${SSHPASS:?Set SSHPASS env var}"
: "${TARGET_HOST:?Set TARGET_HOST env var (e.g. 192.168.1.10)}"
export SSHPASS
DEST="${DEST:-./specpower_results}"
mkdir -p "$DEST"

sshpass -e ssh -o StrictHostKeyChecking=no root@"${TARGET_HOST}" \
  'find /home/SPECpower2008-1.10 -name "*.director.log" -printf "%T@ %p\n" 2>/dev/null | sort -n | tail -1 | cut -d" " -f2-' > /tmp/dlog_path
DP=$(cat /tmp/dlog_path)
echo "director.log: $DP"
if [ -n "$DP" ]; then
  sshpass -e ssh -o StrictHostKeyChecking=no root@"${TARGET_HOST}" "cat $DP" > "$DEST/director.log"
  echo "pulled $(wc -c < "$DEST/director.log") bytes"
fi
sshpass -e scp -o StrictHostKeyChecking=no 'root@"${TARGET_HOST}":/home/SPECpower2008-1.10/test59/logs/*.csv' "$DEST/" && echo "csv pulled"
ls -la "$DEST"
