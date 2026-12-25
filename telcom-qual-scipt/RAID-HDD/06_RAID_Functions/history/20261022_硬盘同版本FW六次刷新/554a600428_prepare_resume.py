from pathlib import Path
p=Path('outputs/20261021_host176_热备_Copyback_重建/disk_fw_same_20261022.sh');s=p.read_text()
s=s.replace('mkdir "$base"','[[ -d "$base" ]]\n[[ $(cat "$base/exit.txt") == 1 ]]\nmv "$base/exit.txt" "$base/initial_capture_exit.txt"\nmv "$base/upgrade01/after" "$base/upgrade01/after_initial_capture"',1)
s=s.replace('ps3cli /call show all > "$d/controllers.txt"','''for attempt in 1 2 3 4 5 6;do
  if ps3cli /call show all > "$d/controllers_attempt$attempt.txt";then cp "$d/controllers_attempt$attempt.txt" "$d/controllers.txt";break;fi
  sleep 10
 done
 [[ -s "$d/controllers.txt" ]]''')
s=s.replace('for label in upgrade01 upgrade02 upgrade03 downgrade01 downgrade02 downgrade03;do','''snapshot "$base/upgrade01/after"
date -Is > "$base/upgrade01/end.txt"
echo "ROUND=upgrade01 FLASH_AND_READBACK=PASS"
for label in upgrade02 upgrade03 downgrade01 downgrade02 downgrade03;do''')
Path('outputs/20261021_host176_热备_Copyback_重建/fw_resume.sh').write_text(s,encoding='utf-8',newline='\n')
