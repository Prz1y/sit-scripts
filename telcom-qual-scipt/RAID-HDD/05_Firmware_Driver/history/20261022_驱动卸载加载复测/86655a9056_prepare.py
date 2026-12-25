from pathlib import Path
root=Path.cwd()
s=(root/'6、驱动测试/存储控制器驱动卸载加载测试/脚本/backup_unload_reload_driver.sh').read_text(encoding='utf-8-sig')
s=s.replace('/root/ps3stor_reload_20261013_1615','/root/raid10i_spare_rebuild_20261021/driver_reload_20261022')
s=s.replace('MOUNTPOINTS','MOUNTPOINT')
s=s.replace("'four_vds_restored':bool(re.search(r'Virtual Drives Count\\s*=\\s*4',after)),", "'zero_vds_preserved':len(re.findall(r'Virtual Drives Count\\s*=\\s*0',after))==2,")
s=s.replace('--since "$(cat "$base/unload_start.txt")"','--since "$(date -d "$(cat "$base/unload_start.txt")" \'+%Y-%m-%d %H:%M:%S\')"')
# Refuse any unexpected test volumes or device dependencies before unloading.
s=s.replace('installed=$(modinfo -n ps3stor)', '''ps3cli /call show all > "$base/live_precheck.txt"
[[ $(grep -c 'Virtual Drives Count  = 0' "$base/live_precheck.txt") == 2 ]]
[[ $(grep -cE '^ *\\|65:[0-9]+ .*\\|UGood ' "$base/live_precheck.txt") == 12 ]]
installed=$(modinfo -n ps3stor)''')
(root/'outputs/20261021_host176_热备_Copyback_重建/driver_reload_20261022.sh').write_text(s,encoding='utf-8',newline='\n')
print('SCRIPT_PREPARED')
