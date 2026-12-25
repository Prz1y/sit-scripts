#!/bin/bash
set -u
timeout 25 curl -sk -i -X POST https://10.8.149.206/redfish/v1/SessionService/Sessions \
  -H 'Content-Type: application/json' \
  -d '{"UserName":"yfadmin","Password":"CTCloud@60616@"}' -o /tmp/rf_login_resp.txt -D /tmp/rf_login_hdr.txt
printf 'CURL_RC=%s\n' "$?"
head -c 400 /tmp/rf_login_hdr.txt
printf '\n---BODY---\n'
head -c 500 /tmp/rf_login_resp.txt
printf '\n'
rm -f /tmp/rf_login_resp.txt /tmp/rf_login_hdr.txt
