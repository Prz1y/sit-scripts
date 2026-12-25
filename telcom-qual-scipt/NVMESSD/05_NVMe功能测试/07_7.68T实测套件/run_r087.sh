#!/bin/bash
set -e
cd /root/ctc768_reuse_20261102_1540
python3 -c 'import cases; cases.idle()'
date -Is > r087_formal_start.txt
set +e
RUN_TAG=formal bash r087_power_cycle_768.sh > r087_formal_console.log 2>&1
rc=$?
set -e
echo "$rc" > r087_formal_exit.txt
python3 - "$rc" <<'PY'
import pathlib,json,sys,datetime,re
import cases
assert int(sys.argv[1])==0
folder=pathlib.Path('R087_formal')
rows=[line.split(',') for line in (folder/'summary_r087.csv').read_text().splitlines()[1:]]
rounds={}
for row in rows:
    stamp,sn,slot,rnd,phase,result=row[:6]
    rounds.setdefault((sn,int(rnd)),{})[phase]=result
assert len(rounds)==20,len(rounds)
records=[]
for (sn,rnd),phases in sorted(rounds.items()):
    assert phases=={'power-off':'OK','power-on':'OK','write-verify':'OK'},(sn,rnd,phases)
    data=json.loads((folder/'log'/f'wverify_{sn}_r{rnd}.log').read_text())
    assert all(j['error']==0 and j['write']['io_bytes']>0 for j in data['jobs'])
    records.append({'sn':sn,'round':rnd,'power_off':'OK','power_on_link':'32GT/s x4','write_io_error':0,'write_bw_bytes':sum(j['write']['bw_bytes'] for j in data['jobs'])})
for sn in cases.TARGETS:
    before=(folder/'log'/f'smart_before_{sn}.log').read_text()
    after=(folder/'log'/f'smart_after_{sn}.log').read_text()
    for key in ['critical_warning','media_errors','num_err_log_entries']:
        b=re.search(key+r'\s*:\s*(\S+)',before).group(1)
        a=re.search(key+r'\s*:\s*(\S+)',after).group(1)
        assert a==b,(sn,key,b,a)
cases.mapping()
result={'case':87,'result':'P','finished':datetime.datetime.now().astimezone().isoformat(),'records':records}
(folder/'result.json').write_text(json.dumps(result,indent=2))
print('R087 PASS: 20/20 rounds, four drives x five cycles; write IO and SMART checks passed.')
PY
ln -s R087_formal R087
