#!/bin/bash
set -u
date --iso-8601=seconds
printf '%s\n' '=== REQUIRED: lspci | grep -i sas ==='
lspci | grep -i sas
printf 'pipeline_exit=%s\n' "${PIPESTATUS[*]}"
printf '%s\n' '=== AUTOMATED READ-ONLY OS IDENTIFICATION ==='
python3 - <<'PY'
import subprocess,re,json
def capture(args):
    p=subprocess.run(args,text=True,capture_output=True,timeout=30)
    print('$ '+' '.join(args));print(p.stdout);print('exit='+str(p.returncode))
    return p.returncode,p.stdout
code,cli=capture(['ps3cli','/call','show','all'])
codepci,pci=capture(['lspci','-Dnn'])
functions=re.findall(r'^(\S+) RAID bus controller \[0104\]:.*\[1ff2:30a2\]',pci,re.M)
blocks=re.split(r'^Controller (\d+):',cli,flags=re.M)
controllers=[]
for i in range(1,len(blocks),2):
    b=blocks[i+1]
    def field(name):
        m=re.search(r'^\s*'+re.escape(name)+r'\s*=\s*(.*?)\s*$',b,re.M)
        return m.group(1) if m else None
    controllers.append({'controller':blocks[i],'bdf':field('PCI Address'),'model':field('Product Name'),'brand':field('Brand'),'fw':field('Firmware Version'),'driver':field('Driver Name'),'driver_version':field('Driver Version'),'status':field('Controller Status')})
checks={'controller_query_success':code==0,'two_expected_controller_functions':len(functions)==len(controllers)==2,'pci_cli_bdf_one_to_one':set(functions)=={c['bdf'] for c in controllers},'model_brand_correct':all(c['model']=='3260-10i 4G' and c['brand']=='Linkdata' for c in controllers),'driver_correct':all(c['driver']=='ps3stor' and c['driver_version']=='2.9.0.13' for c in controllers)}
for bdf in functions:
    rc,detail=capture(['lspci','-s',bdf,'-vvv'])
    cap=re.search(r'LnkCap:.*Speed (\S+), Width (x\d+)',detail)
    sta=re.search(r'LnkSta:\s*Speed (\S+), Width (x\d+)',detail)
    checks[bdf+'_full_link']=rc==0 and cap is not None and sta is not None and cap.groups()==sta.groups()==('16GT/s','x8')
    checks[bdf+'_driver_bound']='Kernel driver in use: ps3stor' in detail
print('OS_CHECK_JSON='+json.dumps({'controllers':controllers,'criteria':checks,'verdict':'PASS' if all(checks.values()) else 'Pending'},sort_keys=True))
PY
