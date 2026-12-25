"""Scoped IPv6 port setup, evidence and reversible restoration (stdlib only)."""
import datetime
import hashlib
import ipaddress
import json
import os
import pathlib
import re
import shutil
import subprocess
import time

from .common import now, run_path, write_json
from . import traffic
from .inventory import parse_cpu_list


def _cmd(argv, timeout=20):
    import os
    env = dict(os.environ, LC_ALL='C')
    try:
        p = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           universal_newlines=True, timeout=timeout, env=env)
        return {'argv': argv, 'exit_code': p.returncode, 'output': p.stdout}
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {'argv': argv, 'exit_code': -1, 'output': str(exc)}


def _ok(argv, timeout=20):
    result = _cmd(argv, timeout)
    if result['exit_code']:
        raise RuntimeError(result)
    return result


def _json(argv):
    return json.loads(_ok(argv)['output'])


def _read(path):
    return pathlib.Path(path).read_text().strip()


def parse_ring(text):
    result = {'maximum': {}, 'current': {}}
    section = None
    for line in text.splitlines():
        if 'Pre-set maximums:' in line:
            section = 'maximum'
        elif 'Current hardware settings:' in line:
            section = 'current'
        match = re.match(r'^\s*(RX|TX):\s*(\d+)\s*$', line)
        if section and match:
            result[section][match[1].lower()] = int(match[2])
    if any(set(result[x]) != {'rx', 'tx'} for x in result):
        raise ValueError('Required RX/TX ring values are unavailable')
    return result


def parse_pause(text):
    result = {}
    for line in text.splitlines():
        match = re.match(r'^\s*(Autonegotiate|RX|TX):\s*(on|off)\s*$', line)
        if match:
            result[match[1].lower()] = match[2]
    if set(result) != {'autonegotiate', 'rx', 'tx'}:
        raise ValueError('Required pause values are unavailable')
    return result


def validate_ports(req):
    ports = req.get('ports', [])
    if not ports:
        raise ValueError('IPv6 ports are required')
    names, addresses, networks = set(), set(), set()
    protected = set(req.get('management_interfaces', []))
    for p in ports:
        name = p['iface']
        if not re.fullmatch(r'[A-Za-z0-9_.-]{1,15}', name) or name in names or name in protected:
            raise ValueError('Duplicate, invalid or management interface: ' + name)
        address = ipaddress.IPv6Interface(p['address'])
        peer = ipaddress.IPv6Address(p['peer_ip'])
        if (address.network.prefixlen != 64 or address.ip.is_link_local or
                address.ip.is_unspecified or address.ip.is_multicast or
                peer not in address.network or peer == address.ip):
            raise ValueError('Invalid IPv6 test pair: ' + name)
        if str(address.ip) in addresses or str(address.network) in networks:
            raise ValueError('IPv6 test ports require distinct addresses and /64 networks')
        names.add(name)
        addresses.add(str(address.ip))
        networks.add(str(address.network))
    return ports


def _identity(req):
    actual = _read('/sys/class/dmi/id/product_serial')
    if not req.get('expected_serial') or actual != req['expected_serial']:
        raise RuntimeError('IPv6 chassis identity mismatch: ' + actual)
    return actual


def _links():
    return {x['ifname']: x for x in _json(['ip', '-j', 'address', 'show'])}


def _guard_port(port, row):
    if row.get('master') or row['address'].lower() != port['expected_mac'].lower():
        raise RuntimeError('IPv6 port identity/master mismatch: ' + port['iface'])
    bdf = pathlib.Path('/sys/class/net', port['iface'], 'device').resolve().name
    if bdf != port['expected_bdf']:
        raise RuntimeError('IPv6 BDF mismatch: ' + port['iface'])


def _snapshot(port, row):
    return {'mtu': row['mtu'], 'up': 'UP' in row['flags'],
            'addresses': row.get('addr_info', []),
            'ring': parse_ring(_ok(['ethtool', '-g', port['iface']])['output']),
            'pause': parse_pause(_ok(['ethtool', '-a', port['iface']])['output']),
            'disable_ipv6': _read('/proc/sys/net/ipv6/conf/' + port['iface'] + '/disable_ipv6')}


def precheck(req):
    ports = validate_ports(req)
    serial = _identity(req)
    if int(req.get('settings', {}).get('mtu', 9000)) != 9000:
        raise ValueError('IPv6 qualification requires MTU 9000')
    required = ['ip', 'ethtool', 'ping', 'ss', 'numactl', 'sar', 'ipmitool', 'stdbuf']
    if req.get('settings', {}).get('require_mlxlink', True):
        required.append('mlxlink')
    if req.get('settings', {}).get('scoped_firewall') and not _cmd(['systemctl', 'is-active', 'firewalld'])['exit_code']:
        required.append('nft')
    missing = [x for x in required if not shutil.which(x)]
    if missing:
        raise RuntimeError('Missing IPv6 dependencies: ' + ', '.join(missing))
    binary = req['iperf_binary']
    help_result = _ok([binary, '--help'])
    for flag in ('ipv6_domain', '--sum-only', '--txstart-time'):
        if flag not in help_result['output']:
            raise RuntimeError('iperf2 capability missing: ' + flag)
    links = _links()
    protected = set(req.get('management_interfaces', []))
    for family in ([], ['-6']):
        protected.update(x.get('dev') for x in _json(['ip', '-j'] + family + ['route', 'show', 'default']))
    snapshots = {}
    for port in ports:
        if port['iface'] in protected:
            raise RuntimeError('Protected default-route interface: ' + port['iface'])
        _guard_port(port, links[port['iface']])
        address = str(ipaddress.IPv6Interface(port['address']).ip)
        for name, link in links.items():
            if name != port['iface'] and any(a.get('local') == address for a in link.get('addr_info', [])):
                raise RuntimeError('IPv6 address already exists on ' + name)
        if links[port['iface']].get('operstate') != 'UP':
            raise RuntimeError('Physical link is not UP: ' + port['iface'])
        snapshots[port['iface']] = _snapshot(port, links[port['iface']])
    listening = _ok(['ss', '-H', '-lnt'])['output']
    for port in ports:
        if any(re.search(r':' + str(port['tcp_port']) + r'\s', line) for line in listening.splitlines()):
            raise RuntimeError('Test port is occupied: ' + str(port['tcp_port']))
    return {'status': 'READY', 'serial': serial, 'interfaces': snapshots,
            'iperf_sha256': hashlib.sha256(pathlib.Path(binary).read_bytes()).hexdigest(),
            'iperf_version': _ok([binary, '--version']), 'capabilities': help_result}


def _mutate(state, path, argv):
    record = {'argv': argv, 'started': now()}
    state['mutations'].append(record)
    write_json(path, state)
    result = _cmd(argv)
    record.update(result, finished=now())
    write_json(path, state)
    if result['exit_code']:
        raise RuntimeError(result)


def _sysctl(state, path, iface, value):
    _mutate(state, path, ['sysctl', '-w', 'net.ipv6.conf.' + iface + '.disable_ipv6=' + value])


def wait_dad(ports, timeout):
    deadline = time.monotonic() + timeout
    while True:
        links = _links()
        pending = []
        for port in ports:
            address = str(ipaddress.IPv6Interface(port['address']).ip)
            entries = [x for x in links[port['iface']].get('addr_info', []) if x.get('local') == address]
            if not entries:
                raise RuntimeError('Required IPv6 address is missing: ' + address)
            flags = entries[0].get('flags', [])
            if entries[0].get('dadfailed') or 'dadfailed' in flags:
                raise RuntimeError('IPv6 DAD failed: ' + address)
            if entries[0].get('tentative') or 'tentative' in flags:
                pending.append(address)
        if not pending:
            return links
        if time.monotonic() >= deadline:
            raise RuntimeError('IPv6 DAD timed out: ' + ', '.join(pending))
        time.sleep(0.2)


def prepare(req):
    root = run_path(req)
    statefile = root / 'ipv6_state.json'
    if statefile.exists():
        raise RuntimeError('IPv6 state already exists; use a new attempt after restoration')
    checked = precheck(req)
    ports = validate_ports(req)
    state = {'token': req['token'], 'serial': checked['serial'], 'ports': ports,
             'interfaces': checked['interfaces'], 'mutations': [], 'settings': req.get('settings', {})}
    write_json(statefile, state)
    write_json(root / 'ipv6_precheck.json', checked)
    mtu = int(state['settings'].get('mtu', 9000))
    for port in ports:
        name = port['iface']
        old = state['interfaces'][name]
        address = str(ipaddress.IPv6Interface(port['address']).ip)
        port['address_preexisting'] = any(x.get('local') == address for x in old['addresses'])
        write_json(statefile, state)
        if old['disable_ipv6'] != '0':
            _sysctl(state, statefile, name, '0')
        if not old['up']:
            _mutate(state, statefile, ['ip', 'link', 'set', 'dev', name, 'up'])
        if old['mtu'] != mtu:
            _mutate(state, statefile, ['ip', 'link', 'set', 'dev', name, 'mtu', str(mtu)])
        ring = old['ring']['maximum']
        if old['ring']['current'] != ring:
            _mutate(state, statefile, ['ethtool', '-G', name, 'rx', str(ring['rx']), 'tx', str(ring['tx'])])
        if old['pause']['rx'] != 'off' or old['pause']['tx'] != 'off':
            _mutate(state, statefile, ['ethtool', '-A', name, 'rx', 'off', 'tx', 'off'])
        if not port['address_preexisting']:
            _mutate(state, statefile, ['ip', '-6', 'address', 'add', port['address'], 'dev', name])
    links = wait_dad(ports, float(state['settings'].get('dad_timeout_seconds', 15)))
    applied = {}
    for port in ports:
        live = _snapshot(port, links[port['iface']])
        old = state['interfaces'][port['iface']]
        if (live['mtu'] != mtu or live['ring']['current'] != old['ring']['maximum'] or
                live['pause']['rx'] != 'off' or live['pause']['tx'] != 'off'):
            raise RuntimeError('IPv6 setup readback mismatch: ' + port['iface'])
        applied[port['iface']] = live
    state['prepared'] = True
    write_json(statefile, state)
    result = {'status': 'READY', 'interfaces': applied}
    write_json(root / 'ipv6_applied.json', result)
    return result


def verify(req):
    ports = validate_ports(req)
    _identity(req)
    records = []
    for p in ports:
        src = str(ipaddress.IPv6Interface(p['address']).ip)
        route = _ok(['ip', '-j', '-6', 'route', 'get', p['peer_ip'], 'from', src, 'oif', p['iface']])
        routes = json.loads(route['output'])
        if not routes or routes[0].get('dev') != p['iface']:
            raise RuntimeError('IPv6 route uses wrong interface: ' + p['iface'])
        ping = _ok(['ping', '-6', '-n', '-I', src, '-c', '3', '-W', '2', p['peer_ip']], 12)
        if ' 0% packet loss' not in ping['output']:
            raise RuntimeError('IPv6 ping loss: ' + p['iface'])
        jumbo = _ok(['ping', '-6', '-n', '-M', 'do', '-s', '8952', '-I', src,
                     '-c', '2', '-W', '2', p['peer_ip']], 10)
        if ' 0% packet loss' not in jumbo['output']:
            raise RuntimeError('IPv6 jumbo ping loss: ' + p['iface'])
        neighbor = _ok(['ip', '-j', '-6', 'neigh', 'show', 'to', p['peer_ip'], 'dev', p['iface']])
        if not any(x.get('lladdr', '').lower() == p['peer_mac'].lower() for x in json.loads(neighbor['output'])):
            raise RuntimeError('IPv6 peer MAC mismatch: ' + p['iface'])
        records.append({'iface': p['iface'], 'route': route, 'ping': ping, 'jumbo': jumbo, 'neighbor': neighbor})
    result = {'status': 'CONNECTED', 'ports': records}
    write_json(run_path(req) / 'ipv6_connectivity.json', result)
    return result


def listeners(req):
    deadline = time.monotonic() + 8
    while True:
        result = _ok(['ss', '-H', '-6', '-lntp'])
        missing = []
        for listener in req['listeners']:
            endpoint = '[' + str(ipaddress.IPv6Address(listener['address'])) + ']:' + str(listener['port'])
            matching = [line for line in result['output'].splitlines()
                        if len(line.split()) > 3 and line.split()[3] == endpoint
                        and re.search(r'pid=' + str(listener['pid']) + r'\b', line)]
            if not matching:
                missing.append(endpoint)
        if not missing:
            return {'status': 'READY', 'listeners': req['listeners'], 'ss': result}
        if time.monotonic() >= deadline:
            raise RuntimeError('Owned IPv6 listener missing: ' + ', '.join(missing))
        time.sleep(0.2)


def clock(req):
    return {'epoch': time.time()}


def collect(req):
    root = run_path(req) / 'ipv6_diagnostics'
    root.mkdir(exist_ok=True)
    results = []
    for p in validate_ports(req):
        for label, argv in [('ethtool_stats', ['ethtool', '-S', p['iface']]),
                            ('mlxlink', ['mlxlink', '-d', p['expected_bdf'], '-c'])]:
            result = _cmd(argv, 45)
            result.update(iface=p['iface'], collected=now())
            write_json(root / (p['iface'] + '_' + label + '.json'), result)
            (root / (p['iface'] + '_' + label + '.txt')).write_text(result['output'], encoding='utf-8')
            results.append(result)
    required_mlx = req.get('settings', {}).get('require_mlxlink', True)
    errors = [x for x in results if x['exit_code'] and (required_mlx or x['argv'][0] != 'mlxlink')]
    return {'status': 'COLLECTED' if not errors else 'INCOMPLETE', 'results': results, 'errors': errors}


def _firewall_rules():
    data = _json(['nft', '-j', 'list', 'table', 'inet', 'firewalld'])
    return [x['rule'] for x in data.get('nftables', []) if 'rule' in x], {
        x['chain']['name'] for x in data.get('nftables', []) if 'chain' in x}


def scoped_firewall_prepare(req):
    """Bypass filtering only for owned test tuples, including IPv6 rpfilter."""
    root = run_path(req)
    path = root / 'scoped_firewall_state.json'
    if path.exists():
        raise RuntimeError('Scoped firewall state already exists; restore before a new attempt')
    state = {'token': req['token'], 'serial': _identity(req), 'mode': 'disabled', 'mutations': []}
    write_json(path, state)
    if not req.get('settings', {}).get('scoped_firewall'):
        return {'status': 'READY', 'mode': 'disabled'}
    if _cmd(['systemctl', 'is-active', 'firewalld'])['exit_code']:
        state['mode'] = 'firewalld_inactive'
        write_json(path, state)
        return {'status': 'READY', 'mode': state['mode']}
    if req.get('role') not in ('dut', 'peer'):
        raise ValueError('Scoped firewall requires a dut/peer role')
    if not re.fullmatch(r'[A-Za-z0-9_.-]{1,128}', req['token']):
        raise ValueError('Invalid firewall ownership token')
    ports = validate_ports(req)
    before, chains = _firewall_rules()
    selected = ('filter_PREROUTING', 'filter_INPUT')
    if not set(selected).issubset(chains):
        raise RuntimeError('Scoped IPv6 firewall requires nftables firewalld filter_PREROUTING/filter_INPUT')
    comment = 'nic_stress_ipv6:' + req['token']
    if any(x.get('comment') == comment for x in before):
        raise RuntimeError('Owned firewall comment already exists')
    state.update(mode='scoped', comment=comment, before=[r for r in before if r.get('chain') in selected])
    write_json(path, state)
    for chain in selected:
        for port in ports:
            tcp_port = int(port['tcp_port'])
            if not 1 <= tcp_port <= 65535:
                raise ValueError('Invalid scoped TCP port')
            argv = ['nft', 'insert', 'rule', 'inet', 'firewalld', chain,
                    'iifname', '"' + port['iface'] + '"',
                    'ip6', 'saddr', str(ipaddress.IPv6Address(port['peer_ip'])),
                    'ip6', 'daddr', str(ipaddress.IPv6Interface(port['address']).ip),
                    'tcp', 'dport' if req['role'] == 'dut' else 'sport', str(tcp_port),
                    'counter', 'accept', 'comment', '"' + comment + '"']
            _mutate(state, path, argv)
    added = [r for r in _firewall_rules()[0] if r.get('comment') == comment]
    if len(added) != len(ports) * len(selected):
        raise RuntimeError('Scoped IPv6 firewall readback is incomplete')
    state['added'] = added
    write_json(path, state)
    return {'status': 'READY', 'mode': 'scoped', 'rules': added}


def scoped_firewall_restore(req):
    root = run_path(req)
    path = root / 'scoped_firewall_state.json'
    if not path.exists():
        failed = req.get('require_state') and req.get('settings', {}).get('scoped_firewall')
        return {'status': 'RESTORE_FAILED' if failed else 'RESTORED', 'not_prepared': True}
    state = json.loads(path.read_text())
    if state.get('token') != req['token'] or state.get('serial') != _identity(req):
        raise RuntimeError('Scoped firewall restoration ownership mismatch')
    changes = []
    if state.get('mode') == 'scoped':
        for rule in _firewall_rules()[0]:
            if rule.get('comment') != state['comment']:
                continue
            if rule.get('chain') not in ('filter_PREROUTING', 'filter_INPUT'):
                raise RuntimeError('Owned firewall rule is in an unexpected chain')
            changes.append(_cmd(['nft', 'delete', 'rule', 'inet', 'firewalld', rule['chain'],
                                 'handle', str(rule['handle'])]))
        remaining = [r for r in _firewall_rules()[0] if r.get('comment') == state['comment']]
    else:
        remaining = []
    errors = [r for r in changes if r['exit_code']]
    result = {'status': 'RESTORE_FAILED' if errors or remaining else 'RESTORED',
              'changes': changes, 'errors': errors, 'remaining': remaining}
    write_json(root / 'scoped_firewall_restored.json', result)
    return result


def _job_cpu_snapshot(job):
    if not traffic._record_matches(job):
        return None
    base = pathlib.Path('/proc', str(job['pid']))
    threads = []
    for task in (base / 'task').iterdir():
        try:
            raw = (task / 'stat').read_text()
            fields = raw[raw.rfind(')') + 2:].split()
            status = {s.split(':', 1)[0]: s.split(':', 1)[1].strip()
                      for s in (task / 'status').read_text().splitlines() if ':' in s}
            threads.append({'tid': int(task.name), 'current_cpu': int(fields[36]),
                            'cpu_ticks': int(fields[11]) + int(fields[12]),
                            'allowed_cpus': status['Cpus_allowed_list'],
                            'allowed_memory_nodes': status['Mems_allowed_list']})
        except (OSError, KeyError, ValueError, IndexError):
            continue
    maps = (base / 'numa_maps').read_text().splitlines()
    return {'id': job['id'], 'pid': job['pid'], 'threads': threads,
            'numa_maps': maps[:8] + [s for s in maps if 'heap' in s][:1]}


def observe_affinity(req):
    """Measure only live owned traffic threads; never change their affinity."""
    _identity(req)
    state = json.loads((run_path(req) / traffic._STATE_NAME).read_text())
    if state.get('token') != req['token']:
        raise RuntimeError('Traffic observation ownership mismatch')
    expected = {p['id']: parse_cpu_list(p['binding']['app_cpus']) for p in req['ports']}
    initial = {j['id']: _job_cpu_snapshot(j) for j in state.get('jobs', [])}
    started = time.monotonic()
    time.sleep(0.25)
    observed = [_job_cpu_snapshot(j) for j in state.get('jobs', [])]
    seconds = time.monotonic() - started
    hz = os.sysconf('SC_CLK_TCK')
    errors = []
    for job in observed:
        if not job or not job['threads']:
            errors.append('Owned traffic process/thread disappeared during observation')
            continue
        if job['id'] not in expected:
            errors.append('Unexpected traffic job: ' + job['id'])
            continue
        previous = {t['tid']: t for t in (initial.get(job['id']) or {}).get('threads', [])}
        for thread in job['threads']:
            if not parse_cpu_list(thread['allowed_cpus']).issubset(expected[job['id']]):
                errors.append('Thread CPU mask escaped requested application pool: ' + str(thread['tid']))
            old = previous.get(thread['tid'])
            thread['cpu_percent'] = (100 * (thread['cpu_ticks'] - old['cpu_ticks']) / hz / seconds) if old else None
    if {j['id'] for j in observed if j} != set(expected):
        errors.append('Required four-port live CPU observations are incomplete')
    result = {'status': 'VERIFIED' if not errors else 'INCOMPLETE', 'observed': now(),
              'sample_seconds': seconds, 'jobs': observed, 'errors': errors}
    write_json(run_path(req) / 'workload_affinity.json', result)
    return result


def restore(req):
    root = run_path(req)
    path = root / 'ipv6_state.json'
    if not path.exists():
        return {'status': 'RESTORE_FAILED' if req.get('require_state') else 'RESTORED',
                'not_prepared': True, 'changes': [], 'reason': 'No IPv6 saved state'}
    state = json.loads(path.read_text())
    if state.get('token') != req['token'] or state.get('serial') != _identity(req):
        raise RuntimeError('IPv6 restoration ownership mismatch')
    changes, errors = [], []
    for p in reversed(state['ports']):
        name = p['iface']
        try:
            links = _links()
            _guard_port(p, links[name])
            old = state['interfaces'][name]
            address = str(ipaddress.IPv6Interface(p['address']).ip)
            attempted_add = any(x.get('argv') == ['ip', '-6', 'address', 'add', p['address'], 'dev', name]
                                for x in state['mutations'])
            if attempted_add and not p.get('address_preexisting') and any(x.get('local') == address for x in links[name].get('addr_info', [])):
                changes.append(_cmd(['ip', '-6', 'address', 'del', p['address'], 'dev', name]))
            live = _snapshot(p, links[name])
            if live['pause'] != old['pause']:
                changes.append(_cmd(['ethtool', '-A', name, 'autoneg', old['pause']['autonegotiate'],
                                     'rx', old['pause']['rx'], 'tx', old['pause']['tx']]))
            ring = old['ring']['current']
            if live['ring']['current'] != ring:
                changes.append(_cmd(['ethtool', '-G', name, 'rx', str(ring['rx']), 'tx', str(ring['tx'])]))
            if live['mtu'] != old['mtu']:
                changes.append(_cmd(['ip', 'link', 'set', 'dev', name, 'mtu', str(old['mtu'])]))
            if live['disable_ipv6'] != old['disable_ipv6']:
                changes.append(_cmd(['sysctl', '-w', 'net.ipv6.conf.' + name + '.disable_ipv6=' + old['disable_ipv6']]))
            if live['up'] != old['up']:
                changes.append(_cmd(['ip', 'link', 'set', 'dev', name, 'up' if old['up'] else 'down']))
            row = _links()[name]
            after = _snapshot(p, row)
            for key in ('mtu', 'up', 'pause', 'disable_ipv6'):
                if after[key] != old[key]:
                    errors.append(name + ' restoration mismatch: ' + key)
            if after['ring']['current'] != old['ring']['current']:
                errors.append(name + ' restoration mismatch: ring')
            before_addresses = {(x['family'], x['local'], x['prefixlen']) for x in old['addresses']}
            after_addresses = {(x['family'], x['local'], x['prefixlen']) for x in row.get('addr_info', [])}
            if before_addresses != after_addresses:
                errors.append(name + ' restoration mismatch: addresses')
        except Exception as exc:
            errors.append(name + ': ' + str(exc))
    errors.extend(str(x) for x in changes if x['exit_code'])
    result = {'status': 'RESTORED' if not errors else 'RESTORE_FAILED', 'changes': changes, 'errors': errors}
    write_json(root / 'ipv6_restored.json', result)
    return result
