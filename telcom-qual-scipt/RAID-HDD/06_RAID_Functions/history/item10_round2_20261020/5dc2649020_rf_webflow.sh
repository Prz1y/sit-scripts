#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 20 curl -sk "$BMC/" -o /tmp/login.html
echo "--- html size: $(wc -c < /tmp/login.html)"
grep -oE 'src="[^"]+\.js[^"]*"' /tmp/login.html | head -10
grep -oE 'href="[^"]+"' /tmp/login.html | head -10
for js in $(grep -oE 'src="[^"]+\.js[^"]*"' /tmp/login.html | sed 's/src="//;s/"//' | head -5); do
  case "$js" in
    http*) url="$js";;
    /*) url="$BMC$js";;
    *) url="$BMC/$js";;
  esac
  echo "--- fetch $url"
  timeout 20 curl -sk "$url" -o /tmp/app.js
  wc -c /tmp/app.js
  grep -oE '"/[a-zA-Z0-9_/.-]*(login|session|auth|Login)[a-zA-Z0-9_/.-]*"' /tmp/app.js | sort -u | head -10
  grep -oE '(post|get)\("[^"]+"' /tmp/app.js | sort -u | head -10
done
rm -f /tmp/login.html /tmp/app.js
