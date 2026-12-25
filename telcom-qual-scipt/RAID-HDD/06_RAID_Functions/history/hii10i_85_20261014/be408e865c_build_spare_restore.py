from pathlib import Path
p=Path(__file__).parent
old=(p/'restore_after_foreign_clear.sh').read_text(encoding='utf-8')
head=old[:old.index('run identity_after_recovery')].replace('ps3cli_item09_os_85_20261014_round2','ps3cli_item09_spare_85_20261014_1053').replace('terminal_foreign_recovery.txt','terminal_raw.txt')
prefix='''run identity /c1 show all
grep -q 'PCI Address *= *0000:41:00.1' "$out/identity.txt"
run before_vds /c1 /vall show all
grep -q 'ITEM09_SPARE_R1' "$out/before_vds.txt"
grep -q 'ITEM09_RESERVED' "$out/before_vds.txt"
run reinserted_target /c1 /e0 /s0 show all
grep -q 'SN *= *PPH9YBXP' "$out/reinserted_target.txt"
run completed_rebuild /c1 /e0 /s2 show rebuild
grep -q 'Not in Progress' "$out/completed_rebuild.txt"
run stop_locate /c1 /e0 /s0 abort locate
run delete_rebuild_fixture /c1 /v0 del force
run delete_reserved_fixture /c1 /v1 del force
run target_good /c1 /e0 /s0 set good force
run target_recovered /c1 /e0 /s0 show all
grep -Eq '\\|0:0 *\\|[0-9]+ *\\|UGood *\\|' "$out/target_recovered.txt"
ps3cli /c1 /fall show all > "$out/foreign_after_good.txt" || true
if grep -Eq 'Status *= *Success' "$out/foreign_after_good.txt";then run clear_authorized_foreign /c1 /fall delete;fi
run restore_rate /c1 set rebuildrate=30
'''
tail=old[old.index('run restore_raid5_after_foreign_clear'):].replace('RESTORED_LAYOUT_REBUILD_FAILED','RESTORED_LAYOUT_HOTSPARE_REBUILD_PASS')
(p/'restore_after_hotspare_retest_85.sh').write_text(head+prefix+tail,encoding='utf-8')