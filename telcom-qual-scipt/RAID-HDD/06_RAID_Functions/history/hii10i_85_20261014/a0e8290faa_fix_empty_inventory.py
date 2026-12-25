from pathlib import Path
p=Path(__file__).parent/'item09_os_short.sh'
s=p.read_text(encoding='utf-8')
(p.with_name('item09_os_short.first_attempt.sh')).write_text(s,encoding='utf-8')
s=s.replace('base=/root/ps3cli_item09_os_85_20261014','base=/root/ps3cli_item09_os_85_20261014_round2')
s=s.replace(' [[ $rc == 0 ]] && grep -Eq', ''' if [[ "$*" == '/c1 /vall show all' ]] && grep -q 'Description = VD not found' "$base/cases/$current/$label.txt";then
  echo 'QUERY_RESULT=EMPTY_VD_INVENTORY';return 0
 fi
 [[ $rc == 0 ]] && grep -Eq''')
a=s.index('[[ $(grep -c');b=s.index('create(){',a)
s=s[:a]+'''if grep -q '/c1/v[0-9]' "$base/baseline/vds.txt";then echo 'STOP_UNEXPECTED_VD_ON_RESUME';exit 6;fi
grep -q 'Description = VD not found' "$base/baseline/vds.txt"
case_begin prepare_authorized_disks
run empty_inventory /c1 /vall show all
end_case 'PREPARED_AFTER_AUTHORIZED_DELETION_IN_FIRST_ATTEMPT'
'''+s[b:]
# The resume baseline query is allowed to return nonzero for an empty inventory.
s=s.replace('ps3cli /c1 /vall show all > "$base/baseline/vds.txt"','ps3cli /c1 /vall show all > "$base/baseline/vds.txt" || true')
p.write_text(s,encoding='utf-8')