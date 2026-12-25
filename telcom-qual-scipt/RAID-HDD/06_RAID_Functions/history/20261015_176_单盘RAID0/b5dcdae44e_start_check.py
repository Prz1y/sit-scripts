import runpy
from pathlib import Path

root = Path(__file__).parent
source = (root/'deploy.py').read_text(encoding='utf-8')
namespace = {'__file__': str(root/'deploy.py')}
exec(source.split("for path in list(root.glob('*.sh'))", 1)[0], namespace)
command = "cd /root/hdd_12raid0_20261015 && date -Is && cat state.txt && cat baseline/pcie_link.txt && if test -f smoke_verdict.txt; then cat smoke_verdict.txt; fi; tmux has-session -t hdd_12raid0_20261015 && echo TMUX_RUNNING; ps -eo pid,ppid,comm,args | awk '$3 == \"bash\" && $0 ~ /^ *[0-9]+ +[0-9]+ +bash +bash hdd_fio_test.sh/ {print; runner=$1} $3 == \"fio\" {parent[$2]++} END {for(p in parent) if(p == runner) print \"FIO_PARENT_COUNT=\" parent[p]}'"
output = namespace['call'](command)
(root/'启动核验.txt').write_bytes(output)
print(output.decode(errors='replace'))
