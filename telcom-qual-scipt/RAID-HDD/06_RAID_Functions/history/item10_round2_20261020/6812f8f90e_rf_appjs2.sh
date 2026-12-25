#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 20 curl -sk --compressed "$BMC/" -o /tmp/l.html
JS=$(grep -oE 'src="[^"]+\.js[^"]*"' /tmp/l.html | sed 's/src="//;s/"//' | head -3)
echo "JS_FILES=$JS"
mkdir -p /tmp/jsd
i=0
for js in $JS; do
  case "$js" in /*) u="$BMC$js";; *) u="$BMC/$js";; esac
  i=$((i+1))
  timeout 40 curl -sk --compressed "$u" -o /tmp/jsd/app$i.js
done
echo "=== ALL raid actions ==="
grep -ohE '/com/oembmc/controller/raid/entry/action/[A-Za-z0-9_]+' /tmp/jsd/app*.js | sort -u
echo "=== login/session endpoints ==="
grep -ohE '/com/oembmc/[a-zA-Z0-9_/]*[Ll]ogin[a-zA-Z0-9_/]*' /tmp/jsd/app*.js | sort -u | head
grep -ohE '"/[a-zA-Z0-9_/.-]*session[a-zA-Z0-9_/.-]*"' /tmp/jsd/app*.js | sort -u | head
echo "=== password handling hints ==="
grep -ohE '(encrypt|Encrypt|md5|MD5|sha|SHA|publicKey|PUBLIC_KEY|RSA)[a-zA-Z]*' /tmp/jsd/app*.js | sort -u | head -15
rm -rf /tmp/jsd /tmp/l.html
