#!/bin/bash
# 只读：从 host85 侧核查 176 是否在网络上（不修改任何配置）。
export LC_ALL=C
run() {
  printf '\nCOMMAND:'; printf ' %q' "$@"; printf '\n'
  local rc=0
  "$@" || rc=$?
  printf 'EXIT_CODE=%s\n' "$rc"
  return 0
}
date -Is
run hostname
echo '=== ping 176 from 85 ==='
run sh -c "ping -c 3 -W 2 10.8.149.176; echo PING_RC=\$?"
echo '=== tcp 22 from 85 ==='
run sh -c "timeout 5 bash -c 'cat < /dev/null > /dev/tcp/10.8.149.176/22' 2>/dev/null && echo 176_22_OPEN || echo 176_22_CLOSED"
run sh -c "timeout 5 bash -c 'cat < /dev/null > /dev/tcp/10.8.149.85/22' 2>/dev/null && echo 85_22_OPEN || echo 85_22_CLOSED"
echo '=== neigh / arp for 176 ==='
run sh -c "ip neigh | grep -E '10.8.149.176|10.8.149.1 ' || echo NO_NEIGH_ENTRY"
echo '=== who else answers on same segment (sample) ==='
run sh -c "for ip in 10.8.149.6 10.8.149.85 10.8.149.176 10.8.149.206; do ping -c1 -W1 \$ip >/dev/null 2>&1 && echo \$ip UP || echo \$ip DOWN; done"
echo '=== ssh reachability test to 176 (banner only) ==='
run sh -c "timeout 8 ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o BatchMode=yes -o PreferredAuthentications=none root@10.8.149.176 true 2>&1 | tail -3"
date -Is
echo PROBE_DONE
