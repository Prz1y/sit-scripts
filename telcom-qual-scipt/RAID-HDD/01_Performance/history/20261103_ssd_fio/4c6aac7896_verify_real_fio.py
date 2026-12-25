"""Validate real fio smoke output against the user's independent SSD matrix."""
import configparser,csv,json,re,subprocess,sys
from pathlib import Path
sys.stdout.reconfigure(encoding='utf-8')
base=Path(__file__).resolve().parent
rdir=sorted(base.glob('real_fio_[0-9]*'))[-1]
seq=['4k:2:32','64k:2:32','128k:1:32','128k:1:64','128k:1:128','128k:1:256','128k:1:512','256k:2:32','1m:2:32']
rnd=['4k:1:1','4k:1:32','4k:2:32','4k:2:256','4k:4:32','4k:4:64','4k:8:1','4k:8:32','4k:8:64','4k:8:256','4k:16:64','8k:1:32','8k:4:64','8k:8:1','8k:8:32','8k:8:64','64k:2:32','128k:2:64','256k:2:32','1m:2:32']
expected={'seqread':seq,'seqwrite':seq,'randread':rnd,'randwrite':rnd}
expected_files={f'multi_{p}_bs{bs}_nj{nj}_qd{qd}_{disk}.json' for p,combos in expected.items() for combo in combos for bs,nj,qd in [combo.split(':')] for disk in ['ssdA','ssdB']}
actual={p.name for p in (rdir/'json').glob('*.json')}
assert actual==expected_files,(expected_files-actual,actual-expected_files)
for path in (rdir/'jobfile').glob('*.fio'):
    c=configparser.ConfigParser(interpolation=None);c.read(path,encoding='utf-8')
    opts=dict(c['global']);opts.update(c[c.sections()[-1]])
    m=re.fullmatch(r'multi_(\w+)_bs(\w+)_nj(\d+)_qd(\d+)_(ssdA|ssdB)',path.stem)
    assert m,path
    p,bs,nj,qd,disk=m.groups()
    assert opts['rw']=={'seqread':'read','seqwrite':'write','randread':'randread','randwrite':'randwrite'}[p]
    assert (opts['bs'],opts['numjobs'],opts['iodepth'])==(bs,nj,qd)
    assert opts['direct']=='1' and opts['ioengine']=='libaio'
    assert opts['runtime']=='1' and opts['ramp_time']=='0'
    j=json.loads((rdir/'json'/(path.stem+'.json')).read_text())
    assert j['jobs'] and all(job['error']==0 for job in j['jobs'])
prep=list((rdir/'precondition').glob('*.json'))
assert len(prep)==14,len(prep)
for path in prep:
    c=configparser.ConfigParser(interpolation=None);c.read(path.with_suffix('.fio'),encoding='utf-8')
    opts=dict(c['global']);opts.update(c['precondition'])
    assert opts['loops']=='2' and opts['size']=='100%' and opts['numjobs']=='1'
    assert 'runtime' not in opts and 'time_based' not in opts and 'ramp_time' not in opts
    assert opts['rw']==('write' if path.stem.startswith('seq_') else 'randwrite')
    assert opts['bs']==re.search(r'_bs([^_]+)_',path.stem).group(1)
    if path.stem.startswith('seq_'):assert opts['bs']=='128k'
    data=json.loads(path.read_text())
    assert all(j['error']==0 for j in data['jobs'])
    total=sum(j['write']['io_bytes'] for j in data['jobs'])
    assert total==2*8*1024*1024,(path.name,total)
    assert path.with_name(path.name+'.done').is_file()
    assert path.with_name(path.name+'.exit').read_text().strip()=='0'
# Check the entire execution trace, including per-BS preparation boundaries.
trace=[]
for line in (rdir/'logs'/'run.log').read_text().splitlines():
    m=re.search(r'\] (?:PREP )?START (\S+) dev=',line)
    if m:trace.append(m.group(1))
wanted=[]
def prep_names(kind,bs):
    return [f'{kind}_bs{bs}_{disk}'+('_loops' if kind=='rand' else '') for disk in ['ssdA','ssdB']]
def point_names(p,combo):
    bs,nj,qd=combo.split(':');return [f'multi_{p}_bs{bs}_nj{nj}_qd{qd}_{disk}' for disk in ['ssdA','ssdB']]
wanted.extend(prep_names('seq','128k'))
for p in ['seqread','seqwrite']:
    for combo in seq:wanted.extend(point_names(p,combo))
for bs in dict.fromkeys(c.split(':')[0] for c in rnd):
    wanted.extend(prep_names('rand',bs))
    for p in ['randread','randwrite']:
        for combo in rnd:
            if combo.split(':')[0]==bs:wanted.extend(point_names(p,combo))
assert trace==wanted,'Actual preparation/test order differs from the case'
# Windows has openpyxl; regenerate the actual collector's XLSX from real JSON.
p=subprocess.run([sys.executable,str(rdir/'tools'/'collect.py'),str(rdir)],capture_output=True,text=True,encoding='utf-8')
assert p.returncode==0,p.stderr
print(p.stdout)
rows=list(csv.DictReader((rdir/'summary_multi.csv').open(encoding='utf-8-sig')))
assert len(rows)==116,len(rows)
assert (rdir/'missing_points.txt').read_text()==''
assert 'single points found: 0 / 0' in p.stdout
assert 'multi points found: 116 / 116' in p.stdout
for row in rows:
    path=rdir/'json'/f"multi_{row['pattern']}_bs{row['bs']}_nj{row['numjobs']}_qd{row['iodepth']}_{row['disk']}.json"
    direction='write' if row['pattern'].endswith('write') else 'read'
    actual_iops=sum(j[direction]['iops'] for j in json.loads(path.read_text())['jobs'])
    assert float(row['iops'])==round(actual_iops,1)
from openpyxl import load_workbook
wb=load_workbook(rdir/'HDD_test_report.xlsx',read_only=True,data_only=True)
ws=wb['单盘-多盘测试数据']
combo_headers=[cell for row in ws.iter_rows(values_only=True) for cell in row if isinstance(cell,str) and re.fullmatch(r'\w+-\d+-\d+',cell)]
assert len(combo_headers)==58,len(combo_headers)
assert '128k-1-512' in combo_headers and '4k-16-64' in combo_headers
wb.close()
report={
 'validation_only':'Two disposable 8 MiB regular files; not drive acceptance results',
 'fio_version':'3.39','performance_duration_seconds':1,
 'matrix_rounds':58,'devices':2,'performance_json':116,
 'precondition_json':14,'precondition_bytes_per_device_per_stage':16777216,
 'execution_order':'exact match','resume':'116 performance points and all preparation stages skipped',
 'csv_rows':116,'xlsx_combo_headers':58,'missing_points':0,
 'precondition_failure':'job.error rejected even when process exit=0; later performance blocked',
 'alternate_random_mode':'21600-second job generated and checked; not run for six hours'
}
(base/'verification_result.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
