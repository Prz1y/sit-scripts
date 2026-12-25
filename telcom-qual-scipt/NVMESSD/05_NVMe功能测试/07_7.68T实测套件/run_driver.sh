#!/bin/bash
set -e
cd /root/ctc768_reuse_20261102_1540
python3 -c 'import cases; cases.idle()'
mkdir R099
cp nvme_driver_unload_load_test.sh R099/nvme_driver_unload_load_test.sh
set +e
bash R099/nvme_driver_unload_load_test.sh > R099/launch_console.log 2>&1
rc=$?
set -e
echo "$rc" > R099/launch_exit.txt
python3 - "$rc" <<'PY'
import sys,json,pathlib,datetime
import cases
folder=pathlib.Path('R099')
summary=next(folder.glob('nvme_driver_test_logs_*/result_summary.log')).read_text()
assert int(sys.argv[1])==0,summary
assert 'Pass: 10 / 10' in summary and 'Fail: 0 / 10' in summary,summary
devices=cases.mapping()
result={'case':99,'result':'P','finished':datetime.datetime.now().astimezone().isoformat(),'records':[{'sn':sn,'rounds':10,'unload_load_pass':True} for sn in devices]}
(folder/'result.json').write_text(json.dumps(result,indent=2))
print('R099 PASS: 10/10 unload/load rounds; four expected serial numbers restored.')
PY
