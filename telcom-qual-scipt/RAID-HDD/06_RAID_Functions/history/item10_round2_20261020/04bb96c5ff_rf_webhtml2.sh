#!/bin/bash
set -u
BMC=https://10.8.149.206
timeout 20 curl -sk --compressed "$BMC/" -o /tmp/login.html -w "HTTP=%{http_code} URL=%{url_effective}\n" -D /tmp/h.txt
grep -iE "location|set-cookie|content-type" /tmp/h.txt
echo "--- size $(wc -c < /tmp/login.html)"
head -c 1200 /tmp/login.html
rm -f /tmp/login.html /tmp/h.txt
