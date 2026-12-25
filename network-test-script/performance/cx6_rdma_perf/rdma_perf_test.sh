#!/usr/bin/env bash
# Standalone R91-R169 RDMA test runner. Configuration and Python stdlib engine
# are embedded in this one file. Run with Bash on the DUT; no external conf.
set -eu
export RDMA_SCRIPT_PATH="$0"
command -v python3 >/dev/null || { echo 'python3 is required' >&2; exit 2; }
exec python3 - "$@" <<'RDMA_PYTHON'
import argparse
import base64
import concurrent.futures
import csv
import datetime as dt
import fcntl
import hashlib
import ipaddress
import json
import math
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import socket
import struct
import subprocess as sp
import sys
import textwrap
import time
import traceback
import zlib

# ======================= EDIT CONFIGURATION HERE =======================
CONFIG = {
    'dut_management_ip': '10.8.149.193',
    'peer_host': '10.8.149.134',
    'peer_user': 'root',
    'ssh_port': 22,
    # Confirmed from LLDP records; per-run neighbor MAC validation enforces the mapping.
    'topology_confirmed': True,
    'nominal_gbps': 25.0,
    'duration_seconds': 30,
    'multi_uni_seconds': 120,  # R157 leaves test_time unspecified; explicit choice.
    'multi_bi_seconds': 120,
    'cpus_per_port': 4,
    'qp_count': 1,             # BW only. Do not auto-tune after a low result.
    'base_control_port': 18515,
    'ready_timeout': 20,
    'extra_timeout': 90,
    'all_sizes_timeout': 600,
    # Same-HCA diagnostic only. Formal tests always select an IPv4 RoCE v2 GID.
    # RoCE v1 permits internal loopback without adding IPs or changing services.
    'localcheck_gid_type': 'v1',
    'remote_root': '/root/rdma_perf_runs',
    'expected_pci_vendor': '0x15b3',
    'expected_pci_device': '0x101f',
}
# Each NIC must have a confirmed cable peer. Addresses below are proposed test
# subnets, NOT observed configuration. CPU/node/GID overrides may be None (auto).
PAIRS = [
    {'id': 'port1', 'dut_if': 'ens2f0np0', 'peer_if': 'ens2f0np0',
     'dut_cidr': '192.168.230.193/24', 'peer_cidr': '192.168.230.134/24'},
    {'id': 'port2', 'dut_if': 'ens2f1np1', 'peer_if': 'ens2f1np1',
     'dut_cidr': '192.168.231.193/24', 'peer_cidr': '192.168.231.134/24'},
    {'id': 'port3', 'dut_if': 'ens5f0np0', 'peer_if': 'ens5f0np0',
     'dut_cidr': '192.168.232.193/24', 'peer_cidr': '192.168.232.134/24'},
    {'id': 'port4', 'dut_if': 'ens5f1np1', 'peer_if': 'ens5f1np1',
     'dut_cidr': '192.168.233.193/24', 'peer_cidr': '192.168.233.134/24'},
]
# Optional per-pair keys: dut_cpus='0-3', dut_mem=0, dut_gid=3,
# peer_cpus='...', peer_mem=..., peer_gid=... . Unspecified values are discovered.
SIZES = [2 ** n for n in range(1, 26)]
# ========================= END CONFIGURATION ===========================
VERSION = '1.0.2'
CASES = {
    'ib_send_bw': ('网卡ib_send_bw测试', '91-101', 'ib_send_bw', [1500, 9000], 'bw', .90),
    'ib_send_lat': ('网卡ib_send_lat测试', '102-110', 'ib_send_lat', [9000], 'lat', 5.0),
    'ib_read_lat': ('网卡ib_read_lat测试', '111-119', 'ib_read_lat', [9000], 'lat', 10.0),
    'ib_write_lat': ('网卡ib_write_lat测试', '120-128', 'ib_write_lat', [9000], 'lat', 5.0),
    'ib_read_bw': ('网卡ib_read_bw测试', '129-139', 'ib_read_bw', [1500, 9000], 'bw', .90),
    'ib_write_bw': ('网卡ib_write_bw测试', '140-151', 'ib_write_bw', [1500, 9000], 'bw', .90),
    'multi_uni': ('网卡多口单向ib_write_bw测试', '152-160', 'ib_write_bw', [1500, 9000], 'bw', .92),
    'multi_bi': ('网卡多口双向ib_write_bw测试', '161-169', 'ib_write_bw', [1500, 9000], 'bw', 1.84),
}
TOOLS = sorted({c[2] for c in CASES.values()})
SOURCE = b''
FONT_B64 = 'AAAAAAAAAAAAAAAAAAAAAAAQEBAQEBAAGBgAAAAAAAAAbGxsAAAAAAAAAAAAAAAAAAAkJP4kSP5ISAAAAAAAAAAQOFBQMBgUJHggIAAAAAAA4qSo6BAuKkqOAAAAAAAAADBISFgwVJyMfgAAAAAAAAAYGBgAAAAAAAAAAAAAAAAACBAQICAgICAgEBAIAAAAACAQEAgICAgICBAQIAAAAAAQVDh8EAAAAAAAAAAAAAAAAAAQEBD+EBAQAAAAAAAAAAAAAAAAAAAYGBgwAAAAAAAAAAAAADwAAAAAAAAAAAAAAAAAAAAAADAwAAAAAAAAAAQICAgQECAgIEAAAAAAAAAAPCZGSlJiZDwAAAAAAAAAADBQEBAQEBB8AAAAAAAAAAA4RAQECBAgfAAAAAAAAAAAeAQEOAQEBHgAAAAAAAAAABg4KEiI/ggIAAAAAAAAAAB8QEB4BAQMeAAAAAAAAAAAHCBAXGJCQjwAAAAAAAAAAH4CBAwIGBAwAAAAAAAAAAA4RGQ4bEREOAAAAAAAAAAAPEJCRjoCBDgAAAAAAAAAAAAAGBgAABgYAAAAAAAAAAAAABgYAAAYGBgwAAAAAAAAAAQYMGAwGAQAAAAAAAAAAAAAAHwAfAAAAAAAAAAAAAAAQDAYDBgwQAAAAAAAAAAwDAQEOCAAMDAAAAAAAAAAPGRCWqqqqqq8gEQ4AAAAAAAYKCgkRH5CQgAAAAAAAAAAeEREeERERHgAAAAAAAAAABwgQEBAQGA8AAAAAAAAAAB4REJCQkJEeAAAAAAAAAAAfEBAfEBAQHwAAAAAAAAAAHxAQHxAQEBAAAAAAAAAAAA8QICchIREPAAAAAAAAAAAREREfEREREQAAAAAAAAAAHwQEBAQEBB8AAAAAAAAAAB4CAgICAgIcAAAAAAAAAAAREhQUGBQSEQAAAAAAAAAAEBAQEBAQEB8AAAAAAAAAABEZGxuVkbGxgAAAAAAAAAAZGRkVFRMTEwAAAAAAAAAADxEgoKCgkR4AAAAAAAAAAB4REREeEBAQAAAAAAAAAAAeEyEhISEyHggHAAAAAAAAHhERER4TERGAAAAAAAAAAA4QEAwCAQEeAAAAAAAAAAAfBAQEBAQEBAAAAAAAAAAAEJCQkJCQkI8AAAAAAAAAACCgsREbCgoMAAAAAAAAAAAREREVFRUbGwAAAAAAAAAAMZEKDg4KETGAAAAAAAAAACCRGwoEBAQEAAAAAAAAAAAfgQECBAgIHwAAAAAAAAAOCAgICAgICAgICA4AAAAAEAgICAQEAgICAQAAAAAAAA4CAgICAgICAgICDgAAAAAABAoREQAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/gAAAABgMAAAAAAAAAAAAAAAAAAAAAAAOAQ8REw8AAAAAAAAAEBAQHhkREREeAAAAAAAAAAAAAA8YEBAYDwAAAAAAAAABAQEPEREREw0AAAAAAAAAAAAADxCfkBgPgAAAAAAAAAOEBB8EBAQEBAAAAAAAAAAAAAAPkREeEB8QkI8AAAAAEBAQFhkRERERAAAAAAAAAAYGABwEBAQEHwAAAAAAAAAGBgAeAgICAgICAhwAAAAAEBAQExYYFBIRAAAAAAAAABwEBAQEBAQEHwAAAAAAAAAAAAA/tqSkpKSAAAAAAAAAAAAAHhkRERERAAAAAAAAAAAAAA8ZkJCZjwAAAAAAAAAAAAAeGRERER4QEBAAAAAAAAAADxERERMNAQEBAAAAAAAAABcZEBAQEAAAAAAAAAAAAAAPEBwDAR4AAAAAAAAAAAgIPwgICAgPAAAAAAAAAAAAABERERETDwAAAAAAAAAAAAARERsKCgQAAAAAAAAAAAAAERUVFxsJAAAAAAAAAAAAABmLBgoZMYAAAAAAAAAAAAARERoKCgQECDgAAAAAAAAAHwIEBAgfAAAAAAAAAAMEBAQEGAQEBAQEAwAAAAQEBAQEBAQEBAQEBAQAAAAAGAQEBAQDBAQEBAQYAAAAAAAAAAAyGgwAAAAAAAAAAA='

class Blocked(RuntimeError):
    pass

def stamp():
    return dt.datetime.now().astimezone().isoformat(timespec='seconds')

def put_json(p, data):
    p = Path(p); p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_name(p.name + '.tmp')
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf8')
    os.replace(str(tmp), str(p))

def read_json(p):
    return json.loads(Path(p).read_text(encoding='utf8'))

def sha(data):
    return hashlib.sha256(data).hexdigest()

def command(argv, timeout=25, check=True):
    r = sp.run([str(x) for x in argv], stdout=sp.PIPE, stderr=sp.STDOUT,
               encoding='utf8', errors='replace', timeout=timeout,
               env=dict(os.environ, LC_ALL='C', LANG='C'))
    if check and r.returncode:
        raise Blocked('{}: exit {}\n{}'.format(shlex.join(list(map(str, argv))), r.returncode, r.stdout))
    return {'command': list(map(str, argv)), 'exit_code': r.returncode, 'output': r.stdout}

def txt(p, default=''):
    try:
        return Path(p).read_text().strip()
    except (OSError, ValueError):
        return default

def cpuset(s):
    out = set()
    for part in str(s).split(','):
        if not part: continue
        a = part.split('-')
        if len(a) == 1: out.add(int(a[0]))
        elif len(a) == 2: out.update(range(int(a[0]), int(a[1]) + 1))
        else: raise Blocked('Invalid CPU list: ' + str(s))
    return out

def start_ticks(pid):
    try: return Path('/proc/{}/stat'.format(pid)).read_text().rsplit(')', 1)[1].split()[19]
    except OSError: return None

def same_process(pid, ticks):
    return bool(ticks) and start_ticks(pid) == ticks

def occupancy():
    occupied = []
    names = set(TOOLS + ['fio', 'netperf', 'iperf', 'iperf3', 'ctyun_cycle_launch.sh'])
    for p in Path('/proc').glob('[0-9]*/cmdline'):
        try:
            a = p.read_bytes().decode(errors='replace').split('\0')
            # Match actual argv elements, not an embedded Python source string.
            if any(Path(x).name in names for x in a[:3] if x):
                occupied.append({'pid': int(p.parent.name), 'argv': a})
        except OSError: pass
    return occupied

def nic_info(iface):
    n = Path('/sys/class/net') / iface
    if not n.exists(): raise Blocked('Missing test interface: ' + iface)
    dev = (n / 'device').resolve()
    links = json.loads(command(['ip', '-j', 'addr', 'show', 'dev', iface])['output'])
    rdmas = []
    for d in Path('/sys/class/infiniband').glob('*'):
        for port in (d / 'ports').glob('*'):
            gids = []
            for f in sorted((port / 'gids').glob('*'), key=lambda p: int(p.name)):
                gid = txt(f)
                nd = txt(port / 'gid_attrs/ndevs' / f.name)
                typ = txt(port / 'gid_attrs/types' / f.name)
                if nd == iface and gid.replace(':', '').strip('0'):
                    gids.append({'index': int(f.name), 'gid': gid, 'type': typ})
            if gids:
                rdmas.append({'device': d.name, 'port': int(port.name), 'gids': gids,
                              'state': txt(port / 'state'), 'active_mtu': txt(port / 'active_mtu')})
    if len(rdmas) != 1: raise Blocked('Ambiguous or missing RDMA mapping for ' + iface)
    return {'interface': iface, 'bdf': dev.name, 'vendor': txt(dev / 'vendor'),
            'device_id': txt(dev / 'device'), 'mac': txt(n / 'address'),
            'numa': int(txt(dev / 'numa_node', '-1')), 'speed_mbps': int(txt(n / 'speed', '-1')),
            'carrier': txt(n / 'carrier'), 'link': links[0], 'rdma': rdmas[0]}

def inventory(ifaces):
    required = TOOLS + ['numactl', 'ip', 'ss', 'ethtool', 'mst', 'systemctl', 'bash', 'stdbuf']
    missing = [x for x in required if not shutil.which(x)]
    if missing: raise Blocked('Missing tools: ' + ', '.join(missing))
    helps = {t: command([t, '--help'], check=False) for t in TOOLS}
    for t, h in helps.items():
        if '--duration' not in h['output']:
            raise Blocked(t + ' does not advertise duration mode; no silent substitution')
    nodes = {}
    for n in Path('/sys/devices/system/node').glob('node[0-9]*'):
        nodes[n.name[4:]] = {'cpus': txt(n / 'cpulist'), 'meminfo': txt(n / 'meminfo')}
    addresses = json.loads(command(['ip', '-j', 'addr', 'show'])['output'])
    return {'time': stamp(), 'hostname': socket.gethostname(), 'uid': os.geteuid(),
            'machine_id': txt('/etc/machine-id'), 'boot_id': txt('/proc/sys/kernel/random/boot_id'),
            'kernel': os.uname().release, 'busy': occupancy(),
            'allowed_cpus': sorted(os.sched_getaffinity(0)), 'nodes': nodes,
            'nics': {i: nic_info(i) for i in ifaces}, 'addresses': addresses,
            'routes': command(['ip', '-j', 'route', 'show', 'table', 'all'])['output'],
            'helps': helps, 'mst': command(['mst', 'status', '-v'], check=False),
            'firewalld': command(['systemctl', 'is-active', 'firewalld'], check=False)['output'].strip(),
            'versions': {t: command([t, '--version'], check=False)['output'].strip() for t in TOOLS}}

def choose_bindings(inv, pairs, role, localcheck=False):
    used = set(); out = {}
    for p in pairs:
        n = inv['nics'][p[role + '_if']]
        if n['vendor'] != CONFIG['expected_pci_vendor'] or n['device_id'] != CONFIG['expected_pci_device']:
            raise Blocked('PCI identity mismatch: ' + n['interface'])
        mem = p.get(role + '_mem', n['numa'])
        if mem is None: mem = n['numa']
        if mem < 0 or str(mem) not in inv['nodes']:
            raise Blocked('NUMA node is unknown; set explicit ' + role + '_mem')
        available = cpuset(inv['nodes'][str(mem)]['cpus']) & set(inv['allowed_cpus'])
        override = p.get(role + '_cpus')
        cpus = cpuset(override) if override else set(sorted(available - used)[:CONFIG['cpus_per_port']])
        if not cpus or not cpus <= available or cpus & used:
            raise Blocked('Invalid or overlapping CPU binding for ' + role + '/' + p['id'])
        if not override and len(cpus) != CONFIG['cpus_per_port']:
            raise Blocked('Insufficient disjoint CPUs for ' + p['id'])
        used |= cpus
        out[p['id']] = dict(n, cpus=','.join(map(str, sorted(cpus))), mem=mem)
    return out

def choose_gid(n, cidr, override=None, loopback=False):
    candidates = []
    ip = ipaddress.ip_interface(cidr).ip if cidr else None
    for g in n['rdma']['gids']:
        required_type = CONFIG['localcheck_gid_type'] if loopback else 'v2'
        if required_type not in g['type'].lower(): continue
        v = ipaddress.IPv6Address(g['gid'])
        if loopback or v.ipv4_mapped == ip:
            candidates.append(g)
    if override is not None: candidates = [g for g in candidates if g['index'] == override]
    if not candidates: raise Blocked('No matching ' + required_type + ' GID for ' + n['interface'])
    return candidates[0]['index']

# Each detached wrapper owns one test process group. Only recorded PID/starttime
# pairs are signalled. Raw output is never replaced by parsed summaries.
JOB_WRAPPER = r'''
import os,sys,json,time,signal,subprocess,datetime
from pathlib import Path
j=json.loads(sys.argv[1]); d=Path(j['dir']); child=None; rc=125
stamp=lambda:datetime.datetime.now().astimezone().isoformat(timespec='seconds')
def ticks(p):
 try:return Path('/proc/%s/stat'%p).read_text().rsplit(')',1)[1].split()[19]
 except OSError:return None
def save(name,x):
 p=d/name;t=d/(name+'.tmp');t.write_text(json.dumps(x,indent=2));os.replace(str(t),str(p))
def stop(sig,frame):
 raise InterruptedError('signal %s'%sig)
signal.signal(signal.SIGTERM,stop);signal.signal(signal.SIGINT,stop)
meta={'wrapper_pid':os.getpid(),'wrapper_ticks':ticks(os.getpid()),'started':stamp(),'started_ns':time.time_ns(),'argv':j['argv']}
f=open(d/'output.log','w',buffering=1)
f.write('[root@localhost ~]# '+j['display']+'\n')
f.write('START_TIME='+meta['started']+'\n');f.flush()
try:
 child=subprocess.Popen(j['argv'],stdin=subprocess.DEVNULL,stdout=f,stderr=subprocess.STDOUT,
                        start_new_session=True,env=dict(os.environ,LC_ALL='C',LANG='C'))
 meta.update(child_pid=child.pid,child_ticks=ticks(child.pid));save('started.json',meta)
 rc=child.wait(timeout=j['timeout'])
except subprocess.TimeoutExpired:
 rc=124
except InterruptedError:
 rc=130
except BaseException as e:
 f.write('WRAPPER_ERROR='+repr(e)+'\n');rc=125
finally:
 if child is not None and child.poll() is None:
  os.killpg(child.pid,signal.SIGTERM)
  try:child.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait()
 meta.update(finished=stamp(),finished_ns=time.time_ns(),exit_code=rc)
 f.write('END_TIME='+meta['finished']+'\nexit_code: '+str(rc)+'\n');f.close();save('exit.json',meta)
'''

def job_dir(req):
    p = Path(req['dir']).resolve()
    allowed = Path(CONFIG['remote_root']).resolve()
    if allowed not in p.parents: raise Blocked('Job path is outside remote_root')
    return p

def agent(op, req):
    if op == 'inventory': return inventory(req['interfaces'])
    if op == 'binding':
        code = 'import os,json,subprocess;print(json.dumps({"cpus":sorted(os.sched_getaffinity(0)),"numactl":subprocess.check_output(["numactl","--show"]).decode(),"status":open("/proc/self/status").read()}))'
        return command(['numactl', '--physcpubind=' + req['cpus'], '--membind=' + str(req['mem']),
                        'python3', '-c', code])
    if op == 'prepare':
        d = job_dir(req); d.mkdir(parents=True, exist_ok=True)
        statefile = d / 'state.json'
        if statefile.exists(): raise Blocked('Unrestored state already exists: ' + str(statefile))
        state = {'time': stamp(), 'machine_id': txt('/etc/machine-id'), 'nics': {},
                 'firewalld': command(['systemctl', 'is-active', 'firewalld'], check=False)['output'].strip(),
                 'mst_before': command(['mst', 'status', '-v'], check=False), 'mst_started': False}
        for x in req['ports']:
            state['nics'][x['interface']] = {'link': nic_info(x['interface'])['link'], 'added': []}
        put_json(statefile, state)  # Durable before the first configuration change.
        changes = []
        for x in req['ports']:
            iface = x['interface']; old = state['nics'][iface]['link']
            changes.append(command(['ip', 'link', 'set', 'dev', iface, 'up']))
            ip = ipaddress.ip_interface(x['cidr'])
            existing = [a['local'] + '/' + str(a['prefixlen']) for a in old['addr_info'] if a['family'] == 'inet']
            if str(ip) not in existing:
                # Journal intent before mutation, so interrupted prepare can recover.
                state['nics'][iface]['added'].append(str(ip)); put_json(statefile, state)
                changes.append(command(['ip', 'addr', 'add', str(ip), 'dev', iface]))
        if state['firewalld'] == 'active': changes.append(command(['systemctl', 'stop', 'firewalld']))
        if not Path('/dev/mst').exists() or not list(Path('/dev/mst').glob('*')):
            state['mst_started'] = True; put_json(statefile, state)
            changes.append(command(['mst', 'start']))
        put_json(d / 'prepare.json', changes)
        return state
    if op == 'restore':
        d = job_dir(req); sf = d / 'state.json'
        if not sf.exists(): return {'restored': True, 'reason': 'No state was changed'}
        state = read_json(sf)
        if state['machine_id'] != txt('/etc/machine-id'): raise Blocked('Restore machine identity mismatch')
        errors = []; changes = []
        for iface, s in state['nics'].items():
            for cidr in s['added']:
                current = nic_info(iface)['link']['addr_info']
                if any(a.get('local') == str(ipaddress.ip_interface(cidr).ip) and a.get('prefixlen') == ipaddress.ip_interface(cidr).network.prefixlen for a in current):
                    changes.append(command(['ip', 'addr', 'del', cidr, 'dev', iface], check=False))
            old = s['link']
            changes.append(command(['ip', 'link', 'set', 'dev', iface, 'mtu', str(old['mtu'])], check=False))
            changes.append(command(['ip', 'link', 'set', 'dev', iface, 'up' if 'UP' in old['flags'] else 'down'], check=False))
            now = nic_info(iface)['link']
            if now['mtu'] != old['mtu'] or ('UP' in now['flags']) != ('UP' in old['flags']): errors.append(iface + ' link restore mismatch')
            key = lambda a: (a.get('family'), a.get('local'), a.get('prefixlen'))
            if set(map(key, now['addr_info'])) != set(map(key, old['addr_info'])): errors.append(iface + ' address restore mismatch')
        if state['firewalld'] == 'active': changes.append(command(['systemctl', 'start', 'firewalld'], check=False))
        if state['mst_started']: changes.append(command(['mst', 'stop'], check=False))
        current_fw = command(['systemctl', 'is-active', 'firewalld'], check=False)['output'].strip()
        if current_fw != state['firewalld']: errors.append('firewalld restore mismatch')
        errors += ['restore command exit ' + str(x['exit_code']) for x in changes if x['exit_code']]
        result = {'restored': not errors, 'errors': errors, 'changes': changes, 'time': stamp()}
        put_json(d / ('restore_' + str(time.time_ns()) + '.json'), result)
        return result
    if op == 'mtu':
        result = []
        for i in req['interfaces']:
            result.append(command(['ip', 'link', 'set', 'dev', i, 'mtu', str(req['mtu'])]))
            result.append(command(['ip', '-j', 'link', 'show', 'dev', i]))
            if json.loads(result[-1]['output'])[0]['mtu'] != req['mtu']:
                raise Blocked('MTU readback mismatch: ' + i)
        return result
    if op == 'route':
        return command(['ip', '-j', 'route', 'get', req['ip']])
    if op == 'neighbor':
        return command(['ip', '-j', 'neigh', 'show', 'to', req['ip'], 'dev', req['interface']])
    if op == 'ping':
        return command(['ping', '-n', '-I', req['interface'], '-c', '4', '-W', '2', req['ip']], timeout=15)
    if op == 'spawn':
        d = job_dir(req); d.mkdir(parents=True, exist_ok=False)
        req['display'] = shlex.join(req['argv'])
        put_json(d / 'request.json', req)
        p = sp.Popen([sys.executable, '-c', JOB_WRAPPER, json.dumps(req)], stdin=sp.DEVNULL,
                     stdout=sp.DEVNULL, stderr=sp.DEVNULL, start_new_session=True,
                     env={k: v for k, v in os.environ.items() if k not in ('PEER_PASS', 'SSHPASS')})
        for _ in range(100):
            if (d / 'started.json').exists() or (d / 'exit.json').exists(): return {'dir': str(d), 'pid': p.pid}
            time.sleep(.03)
        raise Blocked('Detached wrapper did not start: ' + str(d))
    if op in ('poll', 'stop', 'fetch'):
        d = job_dir(req)
        start = read_json(d / 'started.json') if (d / 'started.json').exists() else {}
        if op == 'stop' and start and not (d / 'exit.json').exists():
            if same_process(start['wrapper_pid'], start['wrapper_ticks']):
                os.kill(start['wrapper_pid'], signal.SIGTERM)
                for _ in range(80):
                    if (d / 'exit.json').exists(): break
                    time.sleep(.1)
            if same_process(start['child_pid'], start['child_ticks']):
                os.killpg(start['child_pid'], signal.SIGKILL)
        done = read_json(d / 'exit.json') if (d / 'exit.json').exists() else None
        output = (d / 'output.log').read_text(errors='replace') if (d / 'output.log').exists() else ''
        ready = False
        if not done and start:
            listeners = command(['ss', '-H', '-ltnp', 'sport', '=', ':' + str(req.get('port', 0))], check=False)['output']
            ready = ('pid=' + str(start.get('child_pid')) + ',') in listeners
        r = {'started': start, 'done': done, 'ready': ready, 'tail': output[-2000:]}
        if op == 'fetch': r.update(output=output, request=read_json(d / 'request.json'))
        return r
    raise Blocked('Unknown agent operation: ' + op)

class Endpoint:
    def __init__(self, role, local=False): self.role, self.local = role, local
    def call(self, op, data):
        if self.local: return agent(op, data)
        payload = base64.b64encode(json.dumps({'op': op, 'data': data}).encode()).decode()
        opts = ['-p', str(CONFIG['ssh_port']), '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=accept-new']
        args = ['ssh'] + opts + [CONFIG['peer_user'] + '@' + CONFIG['peer_host'],
                                'bash -s -- _agent ' + shlex.quote(payload)]
        env = dict(os.environ)
        if os.environ.get('PEER_PASS'):
            if not shutil.which('sshpass'): raise Blocked('sshpass is required for PEER_PASS authentication')
            args = ['sshpass', '-e'] + args; env['SSHPASS'] = os.environ['PEER_PASS']
        else: args[1:1] = ['-o', 'BatchMode=yes']
        r = sp.run(args, input=SOURCE, stdout=sp.PIPE, stderr=sp.PIPE, timeout=65, env=env)
        if r.returncode: raise Blocked('Peer SSH/agent error: ' + r.stderr.decode(errors='replace') + r.stdout.decode(errors='replace'))
        result = json.loads(r.stdout)
        if 'agent_error' in result: raise Blocked(result['agent_error'])
        return result

# Result parser recognizes column names and units, never a fixed tail/awk field.
def parse_output(output, kind):
    rows = []; headers = []; section = 'total'
    for line in output.splitlines():
        if 'BW local' in line or 'Local BW' in line or 'Local results:' in line: section = 'local'
        if 'BW remote' in line or 'Remote BW' in line or 'Remote results:' in line: section = 'remote'
        if '#bytes' in line:
            headers = re.findall(r'#\w+|BW\s+(?:peak|average)\[[^]]+\]|[^\s]+\[[^]]+\]', line)
            continue
        fields = line.split()
        if not headers or not fields or not fields[0].isdigit(): continue
        try: numbers = list(map(float, fields))
        except ValueError: continue
        if len(numbers) < len(headers): continue
        data = dict(zip(headers, numbers)); row = {'bytes': int(numbers[0]), 'section': section}
        if kind == 'bw':
            key = next((h for h in headers if h.startswith('BW average[')), None)
            if not key: raise Blocked('Missing BW average column')
            unit = key.split('[')[1][:-1]
            if unit in ('Gb/sec', 'Gbit/sec', 'Gbits/sec'): factor = 1.0
            elif unit in ('MB/sec', 'MiB/sec'): factor = 8 * 1024 * 1024 / 1e9
            else: raise Blocked('Unrecognized bandwidth unit: ' + unit)
            row.update(average_gbps=data[key] * factor, source_unit=unit)
        else:
            for short in ('t_min', 't_max', 't_avg'):
                key = next((h for h in headers if h.startswith(short + '[')), None)
                if key:
                    if key.split('[')[1][:-1] not in ('usec', 'us'): raise Blocked('Unrecognized latency unit')
                    row[short + '_us'] = data[key]
            if 't_avg_us' not in row: raise Blocked('Missing t_avg column')
        if any(not math.isfinite(v) or v < 0 for v in row.values() if isinstance(v, float)):
            raise Blocked('Invalid numeric result')
        rows.append(row)
    if not rows: raise Blocked('No measurement rows in tool output')
    return rows

def verdict(case, value, size, diagnostic):
    if diagnostic: return 'DIAGNOSTIC_ONLY', ''
    kind, limit = CASES[case][4:]
    if kind == 'lat':
        if size not in (2, 4, 8, 16): return 'RECORDED', ''
        return ('PASS' if value < limit else 'FAIL'), limit
    if case not in ('multi_uni', 'multi_bi') and size < 65536: return 'RECORDED', ''
    threshold = CONFIG['nominal_gbps'] * limit
    return ('PASS' if value >= threshold else 'FAIL'), threshold

def excel_reference(case, mode, mtu):
    first = int(CASES[case][1].split('-')[0])
    if case.startswith('multi_'):
        server, client, criterion = first+4, first+5, first+6
        setup = first+1 if mtu == 1500 else first+7
        port_repeat, mtu_repeat = '', 'R'+str(first+8) if mtu == 9000 else ''
    else:
        extra = 1 if case == 'ib_write_bw' else 0
        offset = 4 if mode == 'all_sizes' else 6
        server, client = first+offset+extra, first+offset+extra+1
        criterion, port_repeat = first+7+extra, 'R'+str(first+8+extra)
        setup = first+1 if CASES[case][4] == 'lat' or mtu == 1500 else first+9+extra
        mtu_repeat = 'R'+str(first+10+extra) if CASES[case][4]=='bw' and mtu==9000 else ''
    return {'workbook_sheet':'内核态功能测试', 'server_step_row':'R'+str(server),
            'client_step_row':'R'+str(client), 'criterion_row':'R'+str(criterion),
            'mtu_setup_row':'R'+str(setup), 'port_repeat_row':port_repeat,
            'mtu_repeat_row':mtu_repeat}

def write_csv(p, rows, headers=None):
    p = Path(p); p.parent.mkdir(parents=True, exist_ok=True)
    headers = headers or list(dict.fromkeys(k for r in rows for k in r))
    with p.open('w', encoding='utf-8-sig', newline='') as f:
        # Reject accidental column loss instead of silently discarding fields.
        w = csv.DictWriter(f, fieldnames=headers, extrasaction='raise'); w.writeheader(); w.writerows(rows)

def validate_config():
    if not PAIRS: raise Blocked('At least one port pair is required')
    ids = set(); ips = set()
    for p in PAIRS:
        if not re.fullmatch(r'[A-Za-z0-9_-]+', p['id']) or p['id'] in ids:
            raise Blocked('Pair IDs must be unique safe names')
        ids.add(p['id'])
        a, b = (ipaddress.ip_interface(p[r+'_cidr']) for r in ('dut','peer'))
        if a.version != 4 or b.version != 4 or a.network != b.network or a.ip == b.ip:
            raise Blocked('Each pair needs distinct IPv4 addresses in the same subnet')
        for v in (a.ip,b.ip):
            if str(v) in ips or v.is_loopback or v.is_multicast or v.is_unspecified:
                raise Blocked('Duplicate or invalid test address')
            ips.add(str(v))
        if any(ipaddress.ip_address(CONFIG[k]) in a.network for k in ('dut_management_ip','peer_host')):
            raise Blocked('Test subnet overlaps a management address')
        for role in ('dut','peer'):
            if not re.fullmatch(r'[A-Za-z0-9_.:-]+',p[role+'_if']):
                raise Blocked('Invalid interface name')
    for role in ('dut','peer'):
        if len({p[role+'_if'] for p in PAIRS}) != len(PAIRS):
            raise Blocked('A physical interface is assigned more than once')
    if CONFIG['nominal_gbps'] <= 0 or CONFIG['cpus_per_port'] < 1 or CONFIG['qp_count'] < 1:
        raise Blocked('Rate, CPU count, and QP count must be positive')
    if min(CONFIG[k] for k in ('duration_seconds','multi_uni_seconds','multi_bi_seconds')) < 3:
        raise Blocked('Formal duration must be at least 3 seconds')
    if not 1024 <= CONFIG['base_control_port'] <= 65535-len(PAIRS):
        raise Blocked('Control port range is invalid')

# Standard-library PNG writer; embedded monospace ASCII font, no Pillow dependency.
def terminal_png(p, text):
    text = re.sub(r'\x1b\[[0-?]*[ -/]*[@-~]', '', text).replace('\r\n', '\n')
    lines = []
    for line in text.splitlines(): lines.extend(textwrap.wrap(line.expandtabs(4), 130, replace_whitespace=False, drop_whitespace=False) or [''])
    lines = lines[:100]
    width, height = 1060, max(48, len(lines) * 16 + 20)
    pixels = bytearray(width * height * 3); font = base64.b64decode(FONT_B64)
    for y, line in enumerate(lines):
        for x, c in enumerate(line):
            code = ord(c) if 32 <= ord(c) < 127 else 63
            for dy in range(16):
                row = font[(code - 32) * 16 + dy]
                for dx in range(8):
                    if row & (1 << (7 - dx)):
                        pos = ((y * 16 + dy + 10) * width + x * 8 + dx + 10) * 3
                        pixels[pos:pos+3] = bytes((210, 210, 210))
    raw = b''.join(b'\0' + pixels[y*width*3:(y+1)*width*3] for y in range(height))
    def chunk(k, v): return struct.pack('!I', len(v)) + k + v + struct.pack('!I', zlib.crc32(k + v) & 0xffffffff)
    Path(p).write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('!2I5B', width, height, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))


def build_command(case, binding, point, peer_address=None, diagnostic=False):
    tool, kind = CASES[case][2], CASES[case][4]
    argv = [tool, '-d', binding['rdma']['device'], '-i', str(binding['rdma']['port']),
            '-x', str(binding['gid']), '-p', str(point['control_port']), '-F']
    if kind == 'bw':
        argv += ['--report_gbits']
        if CONFIG['qp_count'] != 1: argv += ['-q', str(CONFIG['qp_count'])]
    if case == 'multi_bi': argv += ['-b', '--report-both']
    if point['mode'] == 'all_sizes':
        argv += ['-a']
        if diagnostic: argv += ['-n', '100']
    else:
        argv += ['-D', str(point['duration']), '-s', str(point['bytes'])]
        if diagnostic: argv += ['-f', '1']
    if peer_address: argv.append(peer_address)
    # The shell prints inherited affinity then execs the real perftest process.
    prelude = 'numactl --show; grep -E "^(Cpus_allowed_list|Mems_allowed_list):" /proc/self/status; exec "$@"'
    return ['numactl', '--physcpubind=' + binding['cpus'], '--membind=' + str(binding['mem']),
            'bash', '-c', prelude, '_', 'stdbuf', '-oL', '-eL'] + argv

def matrix(cases, pairs, diagnostic=False, localcheck=False, mtu_by_pair=None):
    groups = []
    for case in cases:
        multi = case.startswith('multi_')
        mtus = [mtu_by_pair[pairs[0]['id']]] if localcheck else CASES[case][3]
        for mtu in mtus:
            if multi:
                seconds = 3 if diagnostic else CONFIG['multi_bi_seconds' if case == 'multi_bi' else 'multi_uni_seconds']
                groups.append([{'case': case, 'pair': p['id'], 'mode': 'multi', 'mtu': mtu,
                                'bytes': 1048576, 'duration': seconds,
                                'control_port': CONFIG['base_control_port'] + i}
                               for i, p in enumerate(pairs)])
            else:
                for i, p in enumerate(pairs[:1] if diagnostic else pairs):
                    if localcheck or not diagnostic:
                        groups.append([{'case': case, 'pair': p['id'], 'mode': 'all_sizes', 'mtu': mtu,
                                        'bytes': 0, 'duration': 0, 'control_port': CONFIG['base_control_port'] + i}])
                    for size in ([2 if CASES[case][4] == 'lat' else 65536] if diagnostic else SIZES):
                        groups.append([{'case': case, 'pair': p['id'], 'mode': 'duration', 'mtu': mtu,
                                        'bytes': size, 'duration': 3 if diagnostic else CONFIG['duration_seconds'],
                                        'control_port': CONFIG['base_control_port'] + i}])
    for g in groups:
        for p in g:
            p['id'] = '{}_mtu{}_{}_{}_{}'.format(p['case'], p['mtu'], p['pair'], p['mode'], p['bytes'])
    return groups

def stable_inventory(inv):
    return {'machine_id': inv['machine_id'],
            'nics': {i: {k: n[k] for k in ('bdf', 'mac', 'vendor', 'device_id', 'rdma')}
                     for i, n in inv['nics'].items()}}

def baseline_config(inv):
    return {'machine_id': inv['machine_id'], 'firewalld': inv['firewalld'],
            'mst_output': inv['mst']['output'],
            'nics': {i: {k: n['link'][k] for k in ('mtu', 'flags', 'addr_info')}
                     for i, n in inv['nics'].items()}}

class Run:
    def __init__(self, output, cases, diagnostic=False, localcheck=False, previous=None):
        self.localcheck, self.diagnostic = localcheck, diagnostic
        self.cases = cases; self.pairs = json.loads(json.dumps(PAIRS))
        if localcheck:
            for p in self.pairs: p['peer_if'] = p['dut_if']
        self.endpoints = {'dut': Endpoint('dut', True), 'peer': Endpoint('peer', localcheck)}
        self.output = Path(output).resolve(); self.output.mkdir(parents=True, exist_ok=True)
        self.runid = ('DIAGNOSTIC_' if diagnostic else 'FORMAL_') + dt.datetime.now().strftime('%Y%m%d_%H%M%S_%f')
        self.meta = self.output / '_runs' / self.runid
        if previous:
            old = read_json(Path(previous) / 'manifest.json')
            if old['config'] != CONFIG or old['pairs'] != self.pairs or old['script_sha256'] != sha(SOURCE):
                raise Blocked('Resume requires the same script, configuration, and pair mapping')
            self.runid = old['run_id']; self.meta = Path(previous).resolve(); self.output = Path(old['output'])
            if old['diagnostic'] != diagnostic: raise Blocked('Cannot resume with different evidence scope')
            self.cases = old['cases']
        self.meta.mkdir(parents=True, exist_ok=True)
        self.case_dirs = {c: self.output / CASES[c][0] / self.runid for c in self.cases}
        for p in self.case_dirs.values(): p.mkdir(parents=True, exist_ok=True)
        self.active = []; self.prepared = []; self.bindings = {}; self.inventories = {}
        self.results = []; self.points = {}; self.errors = []; self.restored = True
        self.group_errors = set()
        self.state_path = str(Path(CONFIG['remote_root']) / self.runid / 'state')
        self.manifest = {'run_id': self.runid, 'version': VERSION, 'started': stamp(), 'config': CONFIG,
                         'pairs': self.pairs, 'cases': self.cases, 'diagnostic': diagnostic,
                         'scope': 'SINGLE_HOST_LOOPBACK_ROCE_' + CONFIG['localcheck_gid_type'].upper() if localcheck else ('SMOKE_ONLY' if diagnostic else 'TWO_HOST'),
                         'output': str(self.output), 'script_sha256': sha(SOURCE), 'case_dirs': {c: str(d) for c,d in self.case_dirs.items()}}
        if not previous:
            put_json(self.meta / 'manifest.json', self.manifest)
            (self.meta / 'script_snapshot.sh').write_bytes(SOURCE)
        self.lockfile = open('/tmp/cx6_rdma_perf.lock', 'a+')
        try: fcntl.flock(self.lockfile, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError: raise Blocked('Another local RDMA runner is active')
        self.previous = previous

    def log(self, message):
        line = '[{}] {}'.format(stamp(), message); print(line, flush=True)
        with (self.meta / 'console.log').open('a', encoding='utf8') as f: f.write(line + '\n')

    def preflight(self):
        for role, ep in self.endpoints.items():
            if self.localcheck and role == 'peer': inv = self.inventories['dut']
            else: inv = ep.call('inventory', {'interfaces': [p[role + '_if'] for p in self.pairs]})
            self.inventories[role] = inv
            put_json(self.meta / (dt.datetime.now().strftime('%Y%m%d%H%M%S%f') + '_' + role + '_precheck.json'), inv)
            if inv['uid'] != 0: raise Blocked(role + ' must run as root')
            if inv['busy']: raise Blocked(role + ' is occupied: ' + json.dumps(inv['busy']))
        if not self.localcheck:
            if not CONFIG['topology_confirmed']: raise Blocked('Set topology_confirmed=True only after confirming physical peer mapping')
            if self.inventories['dut']['machine_id'] == self.inventories['peer']['machine_id']:
                raise Blocked('Formal/smoke mode requires two different physical machines; use localcheck for loopback')
            ips = [a['local'] for n in self.inventories['dut']['addresses'] for a in n['addr_info']]
            if CONFIG['dut_management_ip'] not in ips: raise Blocked('DUT management identity does not match configuration')
            # Confirm active SSH routes do not traverse a test interface on either side.
            for role, inv in self.inventories.items():
                tests = {p[role + '_if'] for p in self.pairs}
                routes = json.loads(inv['routes'])
                if any(r.get('dst') == 'default' and r.get('dev') in tests for r in routes):
                    raise Blocked(role + ' test interface carries default/management route')
                target = CONFIG['peer_host'] if role == 'dut' else CONFIG['dut_management_ip']
                route = self.endpoints[role].call('route', {'ip': target})
                if any(r.get('dev') in tests for r in json.loads(route['output'])):
                    raise Blocked(role + ' test interface carries the active management route')
        used_dut = set()
        for role, inv in self.inventories.items():
            pairs = self.pairs
            if self.localcheck and role == 'peer':
                pairs = json.loads(json.dumps(pairs))
                # Allocate distinct sender/receiver CPU sets for same-host validation.
                for p in pairs:
                    n = inv['nics'][p['peer_if']]; node = p.get('peer_mem', n['numa'])
                    available = cpuset(inv['nodes'][str(node)]['cpus']) & set(inv['allowed_cpus'])
                    chosen = sorted(available - used_dut)[:CONFIG['cpus_per_port']]
                    if len(chosen) != CONFIG['cpus_per_port']: raise Blocked('No disjoint localcheck receiver CPUs')
                    p['peer_cpus'] = ','.join(map(str, chosen)); used_dut |= set(chosen)
            self.bindings[role] = choose_bindings(inv, pairs, role)
            if role == 'dut': used_dut = set().union(*(cpuset(n['cpus']) for n in self.bindings[role].values()))
            for pair_id, n in self.bindings[role].items():
                if n['carrier'] != '1' or n['speed_mbps'] != int(CONFIG['nominal_gbps'] * 1000):
                    raise Blocked(role + '/' + pair_id + ': test link is not at the configured nominal rate')
                probe = self.endpoints[role].call('binding', {'cpus': n['cpus'], 'mem': n['mem']})
                b = json.loads(probe['output']); memline = re.search(r'^membind:\s*(.*)', b['numactl'], re.M)
                if b['cpus'] != sorted(cpuset(n['cpus'])) or not memline or set(map(int, memline.group(1).split())) != {n['mem']} or 'policy: bind' not in b['numactl']:
                    raise Blocked('CPU/memory binding did not take effect')
                put_json(self.meta / ('binding_' + str(time.time_ns()) + '_' + role + '_' + pair_id + '.json'), probe)
        current = {r: stable_inventory(i) for r,i in self.inventories.items()}
        identity_file = self.meta / 'identity.json'
        if self.previous:
            old = read_json(identity_file)
            # GIDs can be regenerated after IP restoration. Identity uses BDF/MAC/RDMA port.
            def identities(x):
                return {r: {'machine_id': i['machine_id'], 'nics': {k: (n['bdf'], n['mac'], n['vendor'], n['device_id'], n['rdma']['device'], n['rdma']['port']) for k,n in i['nics'].items()}} for r,i in x.items()}
            if identities(old) != identities(current): raise Blocked('Resume device identity mismatch')
        else: put_json(identity_file, current)
        self.log('Precheck complete: real tools, NIC identities and CPU/memory binding verified')

    def setup(self):
        if not self.localcheck:
            # Recheck occupancy immediately before mutation on both hosts.
            for role, ep in self.endpoints.items():
                inv = ep.call('inventory', {'interfaces': [p[role + '_if'] for p in self.pairs]})
                if inv['busy']: raise Blocked(role + ' became occupied before prepare')
            for role, ep in self.endpoints.items():
                self.prepared.append(role)  # Restore even if prepare fails halfway.
                req = {'dir': self.state_path, 'ports': [{'interface': p[role+'_if'], 'cidr': p[role+'_cidr']} for p in self.pairs]}
                if self.previous:
                    # Prior attempts must first be restored; state files are never overwritten.
                    old = ep.call('restore', {'dir': self.state_path})
                    if not old['restored']: raise Blocked('Previous state could not be restored')
                    req['dir'] = self.state_path + '_' + str(time.time_ns())
                ep_state = ep.call('prepare', req)
                self.prepared[-1] = (role, req['dir'])
                put_json(self.meta / ('prepare_' + str(time.time_ns()) + '_' + role + '.json'), ep_state)
            # Refresh GIDs after assigning test IPv4 addresses. Kernel GID
            # registration can lag behind the successful ip addr command.
            for role, ep in self.endpoints.items():
                deadline = time.monotonic() + 20
                while True:
                    inv = ep.call('inventory', {'interfaces': [p[role + '_if'] for p in self.pairs]})
                    try:
                        for p in self.pairs:
                            n = inv['nics'][p[role+'_if']]
                            choose_gid(n,p[role+'_cidr'],p.get(role+'_gid'))
                            self.bindings[role][p['id']]['rdma'] = n['rdma']
                        break
                    except Blocked:
                        if time.monotonic() >= deadline: raise
                        time.sleep(1)
        for role in ('dut', 'peer'):
            for p in self.pairs:
                n = self.bindings[role][p['id']]
                n['gid'] = choose_gid(n, p[role+'_cidr'], p.get(role+'_gid'), self.localcheck)
        put_json(self.meta / ('resolved_bindings_' + str(time.time_ns()) + '.json'), self.bindings)

    def set_mtu(self, mtu):
        if self.localcheck: return
        for role, ep in self.endpoints.items():
            result = ep.call('mtu', {'interfaces': [p[role+'_if'] for p in self.pairs], 'mtu': mtu})
            put_json(self.meta / ('mtu_' + str(time.time_ns()) + '_' + role + '.json'), result)
        for p in self.pairs:
            for role, other in (('dut','peer'),('peer','dut')):
                route = self.endpoints[role].call('route', {'ip': str(ipaddress.ip_interface(p[other+'_cidr']).ip)})
                if not all(r.get('dev')==p[role+'_if'] for r in json.loads(route['output'])):
                    raise Blocked('Test traffic would use the wrong interface: '+role+'/'+p['id'])
            result = self.endpoints['peer'].call('ping', {'interface': p['peer_if'], 'ip': str(ipaddress.ip_interface(p['dut_cidr']).ip)})
            if not re.search(r'\b0% packet loss', result['output']): raise Blocked('Ping lost packets: ' + p['id'])
            put_json(self.meta / ('ping_' + str(time.time_ns()) + '_' + p['id'] + '.json'), result)
            # Verify the endpoint MAC, not only IP reachability. This also detects
            # stale or crossed physical port mappings before any measured traffic.
            for role, other in (('dut','peer'),('peer','dut')):
                neighbor = self.endpoints[role].call('neighbor', {'interface':p[role+'_if'],
                    'ip':str(ipaddress.ip_interface(p[other+'_cidr']).ip)})
                expected_mac = self.bindings[other][p['id']]['mac'].lower()
                entries = json.loads(neighbor['output'])
                if not any(x.get('lladdr','').lower()==expected_mac for x in entries):
                    raise Blocked('Peer MAC mismatch for '+role+'/'+p['id']+': '+neighbor['output'])
                put_json(self.meta/('peer_mac_'+str(time.time_ns())+'_'+role+'_'+p['id']+'.json'),neighbor)

    def point_path(self, p):
        return self.case_dirs[p['case']] / p['id']

    def done_before(self, p):
        folder = self.point_path(p)
        for f in sorted(folder.glob('attempt_*/point.json'), reverse=True):
            saved = read_json(f)
            if saved.get('status') in ('PASS', 'RECORDED', 'FAIL', 'DIAGNOSTIC_ONLY'):
                # A low result is complete; resume must not cherry-pick a rerun.
                for r in saved['rows']:
                    for role in ('server', 'client'):
                        log = Path(r[role + '_log'])
                        if not log.exists() or sha(log.read_bytes()) != saved['log_sha256'][role]:
                            raise Blocked('Resume evidence is missing or changed: ' + str(log))
                self.results.extend(saved['rows']); self.points[p['id']] = saved
                return True
        return False

    def begin(self, p):
        folder = self.point_path(p); folder.mkdir(parents=True, exist_ok=True)
        attempt = folder / ('attempt_' + dt.datetime.now().strftime('%Y%m%d%H%M%S%f'))
        attempt.mkdir()
        server_role, client_role = ('peer', 'dut') if p['case'] == 'multi_uni' else ('dut', 'peer')
        pair = next(x for x in self.pairs if x['id'] == p['pair'])
        address = '127.0.0.1' if self.localcheck else str(ipaddress.ip_interface(pair[server_role + '_cidr']).ip)
        jobs = {'point': p, 'attempt': attempt, 'roles': {}, 'server_role': server_role, 'client_role': client_role}
        for label, role in [('server', server_role), ('client', client_role)]:
            n = self.bindings[role][p['pair']]
            argv = build_command(p['case'], n, p, address if label == 'client' else None, self.diagnostic)
            remote = str(Path(CONFIG['remote_root']) / self.runid / p['id'] / attempt.name / label)
            jobs['roles'][label] = {'role': role, 'dir': remote, 'port': p['control_port'], 'argv': argv}
        self.active.append(jobs)
        server = jobs['roles']['server']; ep = self.endpoints[server['role']]
        ep.call('spawn', dict(server, timeout=(p['duration'] or CONFIG['all_sizes_timeout']) + CONFIG['extra_timeout']))
        until = time.monotonic() + CONFIG['ready_timeout']
        while time.monotonic() < until:
            status = ep.call('poll', server)
            if status['done']: raise Blocked('Listener exited before client: ' + status['tail'])
            if status['ready']: break
            time.sleep(.25 if ep.local else 1)
        else: raise Blocked('Listener not ready on recorded PID/control port')
        return jobs

    def connect(self, jobs):
        client = jobs['roles']['client']; p = jobs['point']
        self.endpoints[client['role']].call('spawn', dict(client, timeout=(p['duration'] or CONFIG['all_sizes_timeout']) + CONFIG['extra_timeout']))

    def finish(self, jobs):
        p = jobs['point']; attempt = jobs['attempt']; fetched = {}
        until = time.monotonic() + (p['duration'] or CONFIG['all_sizes_timeout']) + CONFIG['extra_timeout'] + 15
        while time.monotonic() < until:
            statuses = {label: self.endpoints[j['role']].call('poll', j) for label,j in jobs['roles'].items()}
            if all(s['done'] for s in statuses.values()): break
            if any(s['done'] and s['done']['exit_code'] for s in statuses.values()):
                for label,j in jobs['roles'].items(): self.endpoints[j['role']].call('stop', j)
                break
            time.sleep(.4 if self.localcheck else 3)
        else:
            for j in jobs['roles'].values(): self.endpoints[j['role']].call('stop', j)
        errors = []; parsed = {}
        for label,j in jobs['roles'].items():
            f = self.endpoints[j['role']].call('fetch', j); fetched[label] = f
            out = attempt / (label + '.log'); out.write_text(f['output'], encoding='utf8')
            put_json(attempt / (label + '_execution.json'), f)
            image_name = dt.datetime.now().strftime('%Y%m%d%H%M%S%f') + '.png'
            text = 'Evidence scope: ' + self.manifest['scope'] + '\n'
            text += 'Source: ' + out.name + ' SHA256=' + sha(out.read_bytes()) + '\n'
            text += 'Excerpt: command plus final output; complete output is in the source log.\n'
            lines = f['output'].splitlines()
            text += '\n'.join(lines if len(lines) <= 55 else lines[:5] + ['... [middle omitted in image only] ...'] + lines[-48:])
            terminal_png(attempt / image_name, text)
            if not f['done'] or f['done']['exit_code'] != 0: errors.append(label + ' nonzero/missing exit')
            # Latency is reported by the client; a successful listener may only
            # print connection details. Its complete output and exit are retained.
            if label == 'client' or p['case'] == 'multi_bi':
                try: parsed[label] = parse_output(f['output'], CASES[p['case']][4])
                except Blocked as e: errors.append(label + ': ' + str(e))
        rows = []
        try:
            if errors: raise Blocked('; '.join(errors))
            client_rows = parsed['client']
            if p['case'] == 'multi_bi':
                # Recognize aggregate/local/remote reports, not just row position.
                if len(client_rows) != 3 or len(parsed['server']) != 3:
                    raise Blocked('Expected total/local/remote BW rows from --report-both; unrecognized format')
                for label in ('client','server'):
                    rr = parsed[label]
                    if [r['section'] for r in rr] != ['total', 'local', 'remote']:
                        raise Blocked('Unrecognized --report-both direction labels')
                    if abs(rr[0]['average_gbps'] - rr[1]['average_gbps'] - rr[2]['average_gbps']) > max(.1, rr[0]['average_gbps'] * .02):
                        raise Blocked('Bidirectional aggregate does not equal local + remote')
                measured = client_rows[:1]
            else: measured = client_rows
            expected = {2**i for i in range(1,24)} if p['mode'] == 'all_sizes' else {p['bytes']}
            if {r['bytes'] for r in measured} != expected or len(measured) != len(expected):
                raise Blocked('Output size matrix incomplete or duplicated')
            # Unidirectional RDMA read/write listeners may print only the final
            # size of an -a sweep. Full matrix acceptance belongs to the client;
            # both process exit codes and complete raw outputs remain required.
            for r in measured:
                value = r.get('average_gbps', r.get('t_avg_us'))
                result, threshold = verdict(p['case'], value, r['bytes'], self.diagnostic)
                row = dict(case=p['case'], case_name=CASES[p['case']][0], workbook_rows=CASES[p['case']][1],
                           scope=self.manifest['scope'], pair=p['pair'], mtu=p['mtu'], mode=p['mode'],
                           bytes=r['bytes'], duration_seconds=p['duration'], average_gbps=r.get('average_gbps', ''),
                           t_min_us=r.get('t_min_us',''), t_max_us=r.get('t_max_us',''), t_avg_us=r.get('t_avg_us',''),
                           threshold=threshold, verdict=result, server_role=jobs['server_role'], client_role=jobs['client_role'],
                           server_exit=0, client_exit=0, server_log=str(attempt/'server.log'), client_log=str(attempt/'client.log'))
                row.update(excel_reference(p['case'],p['mode'],p['mtu']))
                for role in ('dut', 'peer'):
                    n = self.bindings[role][p['pair']]
                    row.update({role+'_interface': n['interface'], role+'_bdf': n['bdf'], role+'_rdma': n['rdma']['device'],
                                role+'_rdma_port': n['rdma']['port'], role+'_gid': n['gid'], role+'_cpus': n['cpus'], role+'_mem': n['mem']})
                if p['case'] == 'multi_bi':
                    row.update(client_local_gbps=client_rows[1]['average_gbps'], client_remote_gbps=client_rows[2]['average_gbps'])
                rows.append(row)
            status = 'DIAGNOSTIC_ONLY' if self.diagnostic else ('FAIL' if any(r['verdict']=='FAIL' for r in rows) else 'PASS')
        except Blocked as e:
            status = 'ERROR'
            if str(e) not in errors and str(e) != '; '.join(errors): errors.append(str(e))
        point = {'point': p, 'status': status, 'errors': errors, 'rows': rows,
                 'log_sha256': {l: sha((attempt/(l+'.log')).read_bytes()) for l in ('server','client')},
                 'finished': stamp()}
        put_json(attempt / 'point.json', point)
        self.results.extend(rows); self.points[p['id']] = point
        self.active.remove(jobs)
        self.log(p['id'] + ': ' + status + (' ' + '; '.join(errors) if errors else ''))
        self.tables()
        if status == 'ERROR': raise Blocked('Execution/parse error; raw evidence retained: ' + str(attempt))

    def tables(self):
        summary = []
        for c in self.cases:
            points = [v for v in self.points.values() if v['point']['case'] == c]
            statuses = [v['status'] for v in points]
            expected = sum(1 for g in self.groups for p in g if p['case'] == c) if hasattr(self, 'groups') else 0
            status = ('DIAGNOSTIC_ONLY' if self.diagnostic else 'PASS') if len(points) == expected and expected else 'INCOMPLETE'
            if 'ERROR' in statuses: status = 'ERROR'
            elif 'FAIL' in statuses: status = 'FAIL' if len(points) == expected else 'INCOMPLETE_WITH_FAIL'
            if c in self.group_errors: status = 'ERROR'
            rows = [r for r in self.results if r['case'] == c]
            write_csv(self.case_dirs[c] / 'results.csv', rows, None if rows else ['case','verdict','client_log','server_log'])
            formal_expected = sum(len(g) for g in matrix([c],self.pairs))
            summary.append({'case': c, 'case_name': CASES[c][0], 'workbook_rows': CASES[c][1], 'scope': self.manifest['scope'],
                            'expected_points': expected, 'completed_points': len(points), 'measurement_rows': len(rows),
                            'formal_expected_points':formal_expected,
                            'formal_completed_points':0 if self.diagnostic else len(points),
                            'pass_rows': sum(r['verdict']=='PASS' for r in rows), 'fail_rows': sum(r['verdict']=='FAIL' for r in rows),
                            'status': status, 'evidence_dir': str(self.case_dirs[c])})
        write_csv(self.meta / 'summary.csv', summary)
        write_csv(self.meta / 'results.csv', self.results, None if self.results else ['case','verdict'])
        put_json(self.meta / 'progress.json', {'time': stamp(), 'run_id': self.runid, 'points': {k:v['status'] for k,v in self.points.items()}, 'errors': self.errors})

    def execute(self):
        self.log('Evidence scope=' + self.manifest['scope'] + '; loopback/smoke never produces formal PASS')
        try:
            self.preflight(); self.setup()
            mtu_map = {p['id']: self.bindings['dut'][p['id']]['link']['mtu'] for p in self.pairs}
            self.groups = matrix(self.cases, self.pairs, self.diagnostic, self.localcheck, mtu_map)
            put_json(self.meta / ('matrix_' + str(time.time_ns()) + '.json'), self.groups)
            self.tables(); current_mtu = None
            for group in self.groups:
                if all(self.done_before(p) for p in group):
                    if len(group)>1:
                        proofs=[read_json(f) for f in self.meta.glob('concurrency_*.json')]
                        if not any(v['case']==group[0]['case'] and v['mtu']==group[0]['mtu'] and v['all_ports_overlapped'] for v in proofs):
                            self.group_errors.add(group[0]['case'])
                            raise Blocked('Concurrent evidence has no successful overlap proof; use a new run')
                    continue
                # Concurrent tests resume as a complete group. Partial groups are not
                # reused as proof that all ports ran simultaneously.
                if len(group)>1 and any(p['id'] in self.points for p in group):
                    raise Blocked('Partial concurrent group exists; select a new run rather than merge concurrency evidence')
                if current_mtu != group[0]['mtu']:
                    current_mtu = group[0]['mtu']; self.set_mtu(current_mtu)
                jobs = [self.begin(p) for p in group]
                # All listeners are ready before launching any concurrent client.
                with concurrent.futures.ThreadPoolExecutor(max_workers=len(jobs)) as pool:
                    list(pool.map(self.connect, jobs))
                for j in jobs: self.finish(j)
                if len(jobs) > 1:
                    # All clients in a multi-port group run on the same physical
                    # host, so their wall-clock ns values can be compared directly.
                    intervals = [read_json(j['attempt']/'client_execution.json')['done'] for j in jobs]
                    overlap = min(x['finished_ns'] for x in intervals) - max(x['started_ns'] for x in intervals)
                    proof = {'case':group[0]['case'],'mtu':group[0]['mtu'],'overlap_ns':overlap,
                             'all_ports_overlapped':overlap>0,'intervals':intervals}
                    put_json(self.meta/('concurrency_'+str(time.time_ns())+'.json'),proof)
                    if overlap <= 0:
                        self.group_errors.add(group[0]['case'])
                        raise Blocked('Multi-port processes did not overlap in time')
        except BaseException as e:
            self.errors.append(str(e)); self.log('STOPPED: ' + str(e))
        finally:
            for j in list(self.active):
                for label, r in j['roles'].items():
                    try:
                        self.endpoints[r['role']].call('stop', r)
                        f = self.endpoints[r['role']].call('fetch', r)
                        (j['attempt']/(label+'.log')).write_text(f['output'], encoding='utf8')
                        put_json(j['attempt']/(label+'_execution.json'), f)
                    except Exception as e: self.errors.append('cleanup: ' + str(e))
            for item in reversed(self.prepared):
                role, state = item if isinstance(item, tuple) else (item, self.state_path)
                try:
                    r = self.endpoints[role].call('restore', {'dir': state})
                    put_json(self.meta/('restore_'+str(time.time_ns())+'_'+role+'.json'), r)
                    if not r['restored']: self.restored=False; self.errors += r['errors']
                except Exception as e: self.restored=False; self.errors.append('restore '+role+': '+str(e))
            if self.localcheck and self.inventories:
                try:
                    after = inventory([p['dut_if'] for p in self.pairs])
                    before = baseline_config(self.inventories['dut'])
                    current = baseline_config(after)
                    put_json(self.meta/'configuration_unchanged.json', {'unchanged':before==current,'before':before,'after':current})
                    if before != current:
                        self.restored = False
                        self.errors.append('Localcheck configuration changed unexpectedly')
                except Exception as e: self.errors.append('Localcheck final verification: '+str(e))
            self.tables()
            overall = 'ERROR' if self.errors else ('FAIL' if any(p['status']=='FAIL' for p in self.points.values()) else ('DIAGNOSTIC_COMPLETE' if self.diagnostic else 'COMPLETED'))
            if hasattr(self,'groups') and len(self.points) != sum(map(len,self.groups)): overall = 'ERROR'
            put_json(self.meta/'completion.json', {'finished':stamp(),'status':overall,'restored':self.restored,
                                                  'errors':self.errors,'completed_points':len(self.points)})
            self.log('RESULT=' + overall + '; summary=' + str(self.meta/'summary.csv'))
            fcntl.flock(self.lockfile, fcntl.LOCK_UN); self.lockfile.close()
        return 2 if self.errors else (1 if overall=='FAIL' else 0)


def selftest():
    # Synthetic fixtures test parsing only; they are not server evidence.
    import unittest
    class Tests(unittest.TestCase):
        def test_units_average_not_peak(self):
            s='#bytes #iterations BW peak[MB/sec] BW average[MB/sec] MsgRate[Mpps]\n65536 100 99999 1000 0.1\n'
            self.assertAlmostEqual(parse_output(s,'bw')[0]['average_gbps'],8.388608)
        def test_latency_duration(self):
            s='#bytes #iterations t_avg[usec]\n2 100 4.999\n'
            self.assertEqual(parse_output(s,'lat')[0]['t_avg_us'],4.999)
            self.assertEqual(verdict('ib_send_lat',5.0,2,False)[0],'FAIL')
        def test_unknown_or_missing(self):
            for s in ('error',' #bytes #iterations BW average[unknown]\n65536 2 3'):
                with self.assertRaises(Blocked): parse_output(s,'bw')
        def test_negative_nan(self):
            for v in ('nan','-2','inf'):
                with self.assertRaises(Blocked): parse_output('#bytes #iterations t_avg[usec]\n2 100 '+v,'lat')
        def test_limits_and_diagnostic(self):
            self.assertEqual(verdict('ib_send_bw',22.5,65536,False)[0],'PASS')
            self.assertEqual(verdict('multi_uni',22.99,1048576,False)[0],'FAIL')
            self.assertEqual(verdict('multi_bi',46,1048576,False)[0],'PASS')
            self.assertEqual(verdict('ib_read_lat',1,2,True)[0],'DIAGNOSTIC_ONLY')
            self.assertEqual(verdict('ib_read_bw',0,2,False)[0],'RECORDED')
        def test_complete_matrix(self):
            m=matrix(list(CASES), PAIRS)
            self.assertEqual(sum(map(len,m)),952)
            self.assertEqual(len(SIZES),25)
            self.assertEqual(SIZES[-1],33554432)
            self.assertTrue(all(len(g)==4 for g in m if g[0]['case'].startswith('multi_')))
        def test_commands(self):
            b={'cpus':'0-3','mem':0,'gid':3,'rdma':{'device':'mlx5_0','port':1}}
            p={'mode':'all_sizes','duration':0,'control_port':18515,'bytes':0}
            a=build_command('ib_write_lat',b,p)
            self.assertIn('ib_write_lat',a);self.assertNotIn('ib_send_lat',a)
            self.assertIn('-a',a);self.assertNotIn('-D',a)
            p.update(mode='multi',bytes=1048576,duration=120)
            a=build_command('multi_bi',b,p,'192.0.2.2')
            self.assertIn('--report-both',a);self.assertIn('--membind=0',a)
        def test_direction_labels(self):
            head='#bytes #iterations BW peak[Gb/sec] BW average[Gb/sec] MsgRate[Mpps]\n'
            s=head+'1048576 10 0 46 0.1\nLocal results:\n'+head+'1048576 10 0 23 0.1\nRemote results:\n'+head+'1048576 10 0 23 0.1\n'
            rows=parse_output(s,'bw')
            self.assertEqual([r['section'] for r in rows],['total','local','remote'])
            self.assertEqual(rows[0]['average_gbps'],rows[1]['average_gbps']+rows[2]['average_gbps'])
        def test_configuration(self):
            validate_config()
            old = PAIRS[0]['peer_cidr']
            try:
                PAIRS[0]['peer_cidr']=PAIRS[0]['dut_cidr']
                with self.assertRaises(Blocked): validate_config()
            finally: PAIRS[0]['peer_cidr']=old
        def test_csv_preserves_later_columns(self):
            import tempfile
            with tempfile.TemporaryDirectory() as d:
                p=Path(d)/'results.csv'
                write_csv(p,[{'case':'ib_send_bw','average_gbps':23},
                             {'case':'multi_bi','average_gbps':46,'client_local_gbps':23,'client_remote_gbps':23}])
                with p.open(encoding='utf-8-sig',newline='') as f:
                    rows=list(csv.DictReader(f))
                self.assertEqual(rows[1]['client_local_gbps'],'23')
                self.assertEqual(rows[1]['client_remote_gbps'],'23')
                with self.assertRaises(ValueError): write_csv(p,[{'hidden':1}],['case'])
        def test_excel_specific_rows(self):
            for case,mode,mtu,server,client,criterion in [
                ('ib_send_bw','all_sizes',1500,'R95','R96','R98'),
                ('ib_write_lat','duration',9000,'R126','R127','R127'),
                ('ib_write_bw','all_sizes',9000,'R145','R146','R148'),
                ('multi_uni','multi',9000,'R156','R157','R158'),
                ('multi_bi','multi',1500,'R165','R166','R167')]:
                row=excel_reference(case,mode,mtu)
                self.assertEqual((row['server_step_row'],row['client_step_row'],row['criterion_row']),(server,client,criterion))
    return 0 if unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Tests)).wasSuccessful() else 1


def main():
    global SOURCE
    args = sys.argv[1:]
    if args and args[0] == '_agent':
        try:
            req = json.loads(base64.b64decode(args[1])); print(json.dumps(agent(req['op'], req['data'])))
        except Exception as e: print(json.dumps({'agent_error': str(e)}))
        return 0
    validate_config()
    scriptpath = Path(os.environ['RDMA_SCRIPT_PATH']).resolve()
    SOURCE = scriptpath.read_bytes()
    parser = argparse.ArgumentParser(description='Standalone CX6 R91-R169 RDMA runner. Edit CONFIG and PAIRS in this file.')
    parser.add_argument('mode', choices=['plan','precheck','precheck-local','localcheck','smoke','all','resume','selftest']+list(CASES))
    parser.add_argument('run_dir', nargs='?')
    parser.add_argument('--output', default=str(scriptpath.parent/'results'))
    a = parser.parse_args(args)
    if a.mode == 'selftest': return selftest()
    if a.mode == 'plan':
        groups=matrix(list(CASES),PAIRS)
        print(json.dumps({'version':VERSION,'configuration':CONFIG,'pairs':PAIRS,
                          'point_count':sum(map(len,groups)), 'case_names':{k:v[0] for k,v in CASES.items()},
                          'fixed_duration_seconds':sum(max(p['duration'] for p in g) for g in groups),
                          'all_sizes_runs':sum(p['mode']=='all_sizes' for g in groups for p in g),
                          'groups':groups},ensure_ascii=False,indent=2));return 0
    if a.mode in ('precheck','precheck-local'):
        local=inventory([p['dut_if'] for p in PAIRS]); print(json.dumps(local,ensure_ascii=False,indent=2))
        if a.mode=='precheck':
            peer=Endpoint('peer').call('inventory',{'interfaces':[p['peer_if'] for p in PAIRS]})
            print(json.dumps(peer,ensure_ascii=False,indent=2))
        return 2 if local['busy'] else 0
    if a.mode == 'resume':
        if not a.run_dir: parser.error('resume requires a previous _runs/<run_id> directory')
        old=read_json(Path(a.run_dir)/'manifest.json')
        run=Run(old['output'],old['cases'],old['diagnostic'],old['scope'].startswith('SINGLE_HOST_LOOPBACK'),a.run_dir)
    else:
        diagnostic=a.mode in ('smoke','localcheck')
        run=Run(a.output,list(CASES) if diagnostic or a.mode=='all' else [a.mode],diagnostic,a.mode=='localcheck')
    def interrupted(sig,frame): raise InterruptedError('Received signal '+str(sig))
    signal.signal(signal.SIGTERM,interrupted);signal.signal(signal.SIGINT,interrupted)
    return run.execute()

if __name__=='__main__':
    try: sys.exit(main())
    except (Blocked, OSError, ValueError, sp.SubprocessError) as e:
        print('BLOCKED: '+str(e),file=sys.stderr);sys.exit(2)
RDMA_PYTHON
