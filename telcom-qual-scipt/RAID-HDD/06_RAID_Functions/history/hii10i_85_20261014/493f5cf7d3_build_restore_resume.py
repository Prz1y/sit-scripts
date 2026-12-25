from pathlib import Path
p=Path(__file__).parent
s=(p/'restore_host85_layout.sh').read_text(encoding='utf-8')
head=s[:s.index('run controller_identity')]
head=head.replace('terminal_raw.txt','terminal_foreign_recovery.txt')
prefix='''run identity_after_recovery /c1 show all
grep -q 'PCI Address *= *0000:41:00.1' "$out/identity_after_recovery.txt"
ps3cli /c1 /vall show all > "$out/empty_before_restore.txt" || true
grep -q 'Description = VD not found' "$out/empty_before_restore.txt"
run authorized_foreign_before_clear /c1 /fall show all
run clear_authorized_foreign /c1 /fall delete
run pds_after_foreign_clear /c1 /e0 /sall show
'''
tail=s[s.index('run restore_raid5'):]
tail=tail.replace('run restore_raid5 ', 'run restore_raid5_after_foreign_clear ').replace('run restore_raid10 ', 'run restore_raid10_after_foreign_clear ')
(p/'restore_after_foreign_clear.sh').write_text(head+prefix+tail,encoding='utf-8')