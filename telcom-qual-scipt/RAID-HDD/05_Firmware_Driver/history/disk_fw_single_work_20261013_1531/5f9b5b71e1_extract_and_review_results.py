from pathlib import Path
import tarfile,json,difflib,re
root=Path('5、存硬盘FW升降级测试')
def unpack(archive,dest):
 dest.mkdir(exist_ok=True)
 with tarfile.open(archive) as t:
  for m in t.getmembers():
   p=Path(m.name)
   if p.is_absolute() or '..' in p.parts:raise ValueError('Unsafe path')
   if m.isfile():
    out=dest/p;out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(t.extractfile(m).read())
unpack(root/'预检查'/'attempt_mode7'/'remote_evidence.tar.gz',root/'预检查'/'attempt_mode7'/'raw')
unpack(root/'预检查'/'attempt_modeE'/'remote_evidence.tar.gz',root/'预检查'/'attempt_modeE'/'raw')
unpack(root/'预检查'/'remote_evidence.tar.gz',root/'预检查'/'attempt_jbod_raw')
unpack(root/'预检查'/'jbod_preparation_restoration.tar.gz',root/'预检查'/'restoration_raw')
base=root/'预检查'/'attempt_mode7'/'raw'/'downgrade01'
final=root/'预检查'/'restoration_raw'
for name in ('dmesg','messages','sel'):
 before=(base/(name+'_before.txt')).read_text(encoding='utf-8',errors='replace').splitlines()
 after=(final/(name+'_final.txt')).read_text(encoding='utf-8',errors='replace').splitlines()
 new=[x[2:] for x in difflib.ndiff(before,after) if x.startswith('+ ')]
 (root/'预检查'/(name+'_new_during_test_and_restoration.txt')).write_text('\n'.join(new)+'\n',encoding='utf-8')
 print(name+' new_lines='+str(len(new)))
 print('\n'.join(x for x in new if re.search(r'error|fail|warn|timeout|fault|abort|offline|degrad',x,re.I))[:4500])
smart=json.loads((final/'smartctl_final_jbod.json').read_text())
print('FINAL_SMART='+json.dumps({'fw':smart['firmware_version'],'health':smart['smart_status'],'error_log':smart['ata_smart_error_log']['extended']['count'],'self_test_errors':smart['ata_smart_self_test_log']['extended']['error_count_total']}))