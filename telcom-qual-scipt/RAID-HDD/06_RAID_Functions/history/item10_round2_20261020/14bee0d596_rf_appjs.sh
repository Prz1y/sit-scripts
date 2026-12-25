#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 20 curl -sk --compressed "$BMC/" -o /tmp/l.html
grep -oE '<script[^>]*src="[^"]+"' /tmp/l.html
grep -oE 'src="[^"]+\.js[^"]*"' /tmp/l.html
for js in $(grep -oE 'src="[^"]+"' /tmp/l.html | sed 's/src="//;s/"$//'); do
  case "$js" in
    /*) u="$BMC$js";; http*) u="$js";; *) u="$BMC/$js";;
  esac
  echo "=== $u"
  timeout 30 curl -sk --compressed "$u" -o /tmp/a.js
  wc -c /tmp/a.js
  grep -oE '"[a-zA-Z0-9_/.-]*(stor|Stor|disk|Disk|drive|Drive|physical|raid|Raid|RAID)[a-zA-Z0-9_/.-]*"' /tmp/a.js | sort -u | head -30
  grep -oE '(url|URL)[: ]*["'"'"'][^"'"'"']+["'"'"']' /tmp/a.js | grep -iE "stor|drive|disk|raid" | head -20
done
rm -f /tmp/l.html /tmp/a.js
