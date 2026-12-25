#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
base=/root/raid10i_item10_os_20261020
out=$base/s2_ug
mkdir -p "$out"
exec > >(tee "$out/terminal.txt") 2>&1
run(){ local label=$1; shift; printf '\n[%s] [root@localhost ~]# ' "$(date -Is)"; printf '%q ' "$@"; printf '\n'; set +e; "$@" 2>&1 | tee "$out/$label.txt"; local rc=${PIPESTATUS[0]}; set -e; printf 'EXIT_CODE=%s\n' "$rc"; return 0; }
[[ $(dmidecode -s system-serial-number) == 202511261 ]] || exit 41
ps3cli /c1 /e0 /s2 show all > "$out/target_before.txt"
grep -q 'SN *= *PPHA391P' "$out/target_before.txt"
grep -Eq '\|0:2 *\|22 *\|GHS' "$out/target_before.txt"
printf '\n=== PHASE A: offline attempt in original GHS state ===\n'
run sel_before_ghs ipmitool sel elist
run set_offline_ghs ps3cli /c1 /e0 /s2 set offline
ps3cli /c1 /e0 /s2 show all > "$out/after_ghs_offline.txt"
run sel_after_ghs ipmitool sel elist
diff -u "$out/sel_before_ghs.txt" "$out/sel_after_ghs.txt" > "$out/sel_added_ghs.txt" || true
printf '\nSEL_ADDED_GHS:\n'; cat "$out/sel_added_ghs.txt"
if grep -Eq '\|0:2 *\|22 *\|GHS' "$out/after_ghs_offline.txt"; then
  printf 'GHS_STATE_UNCHANGED\n'
else
  printf 'GHS_STATE_CHANGED_NEEDS_RESTORE\n'
fi
printf '\n=== PHASE B: remove hot spare, expose UGood, repeat attempts ===\n'
run delete_hotspare ps3cli /c1 /e0 /s2 delete hotsparedrive
ps3cli /c1 /e0 /s2 show all > "$out/after_delete_hs.txt"
if ! grep -Eq '\|0:2 *\|22 *\|UGood' "$out/after_delete_hs.txt"; then
  run set_good_force ps3cli /c1 /e0 /s2 set good force
  ps3cli /c1 /e0 /s2 show all > "$out/after_set_good.txt"
fi
ps3cli /c1 /e0 /s2 show all > "$out/ug_before.txt"
grep -Eq '\|0:2 *\|22 *\|UGood' "$out/ug_before.txt"
run sel_before_ug ipmitool sel elist
run set_offline_ug ps3cli /c1 /e0 /s2 set offline
run set_online_ug_force ps3cli /c1 /e0 /s2 set online force
ps3cli /c1 /e0 /s2 show all > "$out/ug_after.txt"
grep -Eq '\|0:2 *\|22 *\|UGood' "$out/ug_after.txt"
run sel_after_ug ipmitool sel elist
diff -u "$out/sel_before_ug.txt" "$out/sel_after_ug.txt" > "$out/sel_added_ug.txt" || true
printf '\nSEL_ADDED_UG:\n'; cat "$out/sel_added_ug.txt"
echo UG_ATTEMPTS_EVIDENCE_COMPLETE
