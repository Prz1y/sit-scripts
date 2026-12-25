#!/usr/bin/env python3
"""Owned netperf batches and timestamp-bounded sar parsing for the CX6 runner."""
import argparse
import datetime as dt
import json
import math
import os
import pathlib
import re
import signal
import subprocess
import time


def cpu_list(text):
    result = []
    for item in text.split(','):
        bounds = [int(v) for v in item.split('-')]
        result.extend(range(bounds[0], bounds[-1] + 1))
    return result


def parse_netperf(text, protocol):
    rows = [line.split() for line in text.splitlines()
            if re.match(r'^\s*\d+\s+[\d.]+\s+[\d.]+\s+', line)]
    if protocol == 'UDP_STREAM':
        if len(rows) < 2 or len(rows[-2]) != 6 or len(rows[-1]) != 4:
            raise ValueError('Missing UDP sender/receiver result rows')
        send, recv = rows[-2:]
        sent, received, errors = int(send[3]), int(recv[2]), int(send[4])
        return dict(mbps=float(recv[-1]), sender_mbps=float(send[-1]),
                    sent=sent, received=received, lost=max(0, sent-received),
                    extra=max(0, received-sent), errors=errors)
    if not rows or len(rows[-1]) < 5:
        raise ValueError('Missing TCP result row')
    return dict(mbps=float(rows[-1][-1]), lost=0, extra=0, errors=0,
                sent=0, received=0)


def snmp_snapshot(namespace=None):
    content = (subprocess.check_output(['ip','netns','exec',namespace,'cat','/proc/net/snmp'],text=True)
               if namespace else pathlib.Path('/proc/net/snmp').read_text())
    lines = content.splitlines()
    result = {}
    for header, values in zip(lines[::2], lines[1::2]):
        keys, data = header.split(), values.split()
        result[keys[0].rstrip(':')] = dict(zip(keys[1:], map(int, data[1:])))
    return result


def namespace_counters(namespaces):
    snapshots = {ns:snmp_snapshot(ns or None) for ns in namespaces}
    total = {}
    for snapshot in snapshots.values():
        for group, fields in snapshot.items():
            target = total.setdefault(group,{})
            for name,value in fields.items():
                target[name] = target.get(name,0)+value
    return total, snapshots


def port_namespaces(args):
    """Isolate per-port IPv4 fragment tables without moving the physical NICs."""
    manifest = pathlib.Path(args.run_dir)/'00_PREP/port_namespaces.json'
    if args.operation == 'apply':
        if manifest.exists():
            raise ValueError('Namespace manifest already exists')
        plan = []
        added = (manifest.parent/'addresses_added.tsv').read_text().splitlines()
        for port in args.port:
            iface,subnet = port.split('|')[:2]
            ns = args.prefix+iface
            if pathlib.Path('/run/netns',ns).exists():
                raise ValueError('Namespace already exists: '+ns)
            addresses = [row.split('|')[1] for row in added if row.startswith(iface+'|')]
            if not addresses:
                raise ValueError('No owned test addresses: '+iface)
            neigh = json.loads(subprocess.check_output(['ip','-j','neigh','show','dev',iface]))
            parent=json.loads(subprocess.check_output(['ip','-d','-j','link','show','dev',iface]))[0]
            plan.append(dict(iface=iface,namespace=ns,child='cx6p'+subnet,addresses=addresses,
                             link_type=args.link_type,parent_address=parent['address'],
                             parent_promiscuity=parent.get('promiscuity',0),
                             neighbours=[n for n in neigh if n.get('lladdr') and n['dst'].startswith('192.168.'+subnet+'.')]))
        manifest.write_text(json.dumps(plan,indent=2)+'\n')
        keys = ['net.ipv4.ip_no_pmtu_disc','net.ipv4.ipfrag_high_thresh',
                'net.ipv4.ipfrag_low_thresh','net.ipv4.ipfrag_max_dist','net.ipv4.ipfrag_time',
                'net.ipv4.tcp_rmem','net.ipv4.tcp_wmem','net.ipv4.udp_rmem_min','net.ipv4.udp_wmem_min']
        values = {key:subprocess.check_output(['sysctl','-n',key],text=True).strip() for key in keys}
        for item in plan:
            ns,child,iface=item['namespace'],item['child'],item['iface']
            subprocess.check_call(['ip','netns','add',ns])
            mode = 'passthru' if args.link_type == 'macvlan' else 'l2'
            subprocess.check_call(['ip','link','add','link',iface,'name',child,'type',args.link_type,'mode',mode])
            subprocess.check_call(['ip','link','set',child,'netns',ns])
            subprocess.check_call(['ip','-n',ns,'link','set','lo','up'])
            subprocess.check_call(['ip','-n',ns,'link','set',child,'up'])
            if args.link_type == 'macvlan':
                info=json.loads(subprocess.check_output(['ip','-n',ns,'-j','link','show','dev',child]))[0]
                if info['address'] != item['parent_address']:
                    raise ValueError('Passthru MAC differs from its physical parent: '+iface)
            for address in item['addresses']:
                subprocess.check_call(['ip','addr','del',address,'dev',iface])
                subprocess.check_call(['ip','-n',ns,'addr','add',address,'dev',child])
            for key,value in values.items():
                subprocess.check_call(['ip','netns','exec',ns,'sysctl','-w',key+'='+value],stdout=subprocess.DEVNULL)
            for entry in item['neighbours']:
                subprocess.check_call(['ip','-n',ns,'neigh','replace',entry['dst'],'lladdr',entry['lladdr'],
                                       'nud','permanent','dev',child])
    elif manifest.exists():
        plan = json.loads(manifest.read_text())
        for item in plan:
            ns,child=item['namespace'],item['child']
            if args.operation == 'mtu':
                subprocess.check_call(['ip','-n',ns,'link','set',child,'mtu',str(args.mtu)])
            elif pathlib.Path('/run/netns',ns).exists():
                pids = subprocess.check_output(['ip','netns','pids',ns],text=True).split()
                for pid in pids:
                    try:
                        os.kill(int(pid),signal.SIGTERM)
                    except ProcessLookupError:
                        pass
                # Removing the owned virtual interface also handles a still-exiting process.
                present = subprocess.run(['ip','-n',ns,'link','show',child],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode == 0
                if present:
                    subprocess.check_call(['ip','-n',ns,'link','del',child])
                elif pathlib.Path('/sys/class/net',child).exists():
                    subprocess.check_call(['ip','link','del',child])
                subprocess.check_call(['ip','netns','del',ns])
                if pathlib.Path('/run/netns',ns).exists():
                    raise ValueError('Namespace restoration failed: '+ns)
                if 'parent_address' in item:
                    parent=json.loads(subprocess.check_output(['ip','-d','-j','link','show','dev',item['iface']]))[0]
                    if parent['address'] != item['parent_address'] or parent.get('promiscuity',0) != item['parent_promiscuity']:
                        raise ValueError('Physical parent restoration mismatch: '+item['iface'])
        if args.operation == 'restore':
            (manifest.parent/'port_namespaces_restore.txt').write_text('RESTORED\n')


def qdisc_snapshot(ifaces):
    return {iface:json.loads(subprocess.check_output(['tc','-s','-j','qdisc','show','dev',iface]))
            for iface in ifaces}


def tune_qdisc(args):
    run = pathlib.Path(args.run_dir)
    snapshot_file = run/'00_PREP/qdisc_before.json'
    if args.operation == 'restore' and not snapshot_file.exists():
        return
    if snapshot_file.exists():
        original = json.loads(snapshot_file.read_text())
    else:
        original = qdisc_snapshot([p.split('|')[0] for p in args.port])
        for iface, items in original.items():
            root = next(q for q in items if q.get('root'))
            if root['kind'] != 'mq' or root['handle'] != '0:':
                raise ValueError('A custom root qdisc already exists: '+iface)
            if any(q['kind'] not in ('mq','fq_codel') for q in items):
                raise ValueError('Non-default child qdisc: '+iface)
        snapshot_file.write_text(json.dumps(original,indent=2)+'\n')
    rate = None
    if args.protocol == 'UDP_STREAM' and args.payload_mbps > 0:
        fragment_payload = ((args.mtu-20)//8)*8
        fragments = math.ceil((args.size+8)/fragment_payload)
        qdisc_bytes = args.size+8+34*fragments
        rate = math.ceil(args.payload_mbps*1000000*qdisc_bytes/args.size/args.streams)
    for iface, items in original.items():
        current = qdisc_snapshot([iface])[iface]
        root = next(q for q in current if q.get('root'))
        if args.operation == 'restore':
            if root['handle'] == '1:' and root['kind'] == 'mq':
                subprocess.check_call(['tc','qdisc','del','dev',iface,'root'])
            elif root['handle'] != '0:':
                raise ValueError('Unexpected qdisc ownership: '+iface)
            continue
        if root['handle'] == '0:':
            subprocess.check_call(['tc','qdisc','replace','dev',iface,'root','handle','1:','mq'])
        elif root['handle'] != '1:':
            raise ValueError('Unexpected qdisc ownership: '+iface)
        for q in items:
            if not q.get('parent'):
                continue
            queue = int(q['parent'].split(':')[-1],16)
            command = ['tc','qdisc','replace','dev',iface,'parent','1:%x' % queue,
                       'handle','%x:' % (4096+queue),'fq','limit',str(args.limit),
                       'flow_limit',str(args.flow_limit),'maxrate',str(rate)+'bit' if rate else '34gbit']
            # Replacing an existing fq handle can call change(), retaining omitted options.
            # Set every protocol-dependent option, including TCP defaults, on each transition.
            strict = bool(rate and args.strict_udp)
            # Force actual-packet pacing for UDP; reset the high-rate TCP defaults explicitly.
            command += ['low_rate_threshold','32gbit' if strict else '550kbit',
                        'quantum',str((1 if strict else 2)*(args.mtu+14)),
                        'initial_quantum',str((1 if strict else 10)*(args.mtu+14)),
                        'timer_slack','0us' if strict else '10us']
            subprocess.check_call(command)
    current = qdisc_snapshot(original)
    if args.operation == 'restore':
        for iface, items in original.items():
            expected={(q['kind'],q.get('parent')):q['options'] for q in items}
            actual={(q['kind'],q.get('parent')):q['options'] for q in current[iface]}
            if actual != expected:
                raise ValueError('qdisc restoration mismatch: '+iface)
    name='qdisc_restore.json' if args.operation=='restore' else 'qdisc_applied_%d.json' % time.time_ns()
    (run/'00_PREP'/name).write_text(json.dumps(current,indent=2)+'\n')

def neighbours(args):
    run = pathlib.Path(args.run_dir)
    before_file = run/'00_PREP/neighbours_before.json'
    if args.operation == 'apply':
        if before_file.exists():
            before = json.loads(before_file.read_text())
        else:
            before = {}
            for port in args.port:
                iface, subnet = port.split('|')[:2]
                entries = json.loads(subprocess.check_output(['ip','-j','neigh','show','dev',iface]))
                base = '192.168.%s.%s' % (subnet,args.target_suffix)
                peer = next((e for e in entries if e['dst'] == base and e.get('lladdr')),None)
                if not peer:
                    raise ValueError('Peer MAC was not learned for '+iface)
                targets = [base] + ['192.168.%s.%s' % (subnet,args.target_first+i*args.alias_stride) for i in range(args.fanout)]
                before[iface] = dict(entries=entries, mac=peer['lladdr'], targets=targets)
            before_file.write_text(json.dumps(before,indent=2)+'\n')
        for iface, state in before.items():
            for target in state['targets']:
                subprocess.check_call(['ip','neigh','replace',target,'lladdr',state['mac'],
                                       'nud','permanent','dev',iface])
    else:
        if not before_file.exists():
            return
        before = json.loads(before_file.read_text())
        for iface,state in before.items():
            original = {v['dst']:v for v in state['entries']}
            for target in state['targets']:
                subprocess.run(['ip','neigh','del',target,'dev',iface],stderr=subprocess.DEVNULL)
                if target in original:
                    entry = original[target]
                    command = ['ip','neigh','replace',target,'dev',iface,'nud',entry['state'][0].lower()]
                    if entry.get('lladdr'):
                        command += ['lladdr',entry['lladdr']]
                    subprocess.check_call(command)
        (run/'00_PREP/neighbours_restore.txt').write_text('RESTORED\n')


def steer_flows(args):
    run = pathlib.Path(args.run_dir)
    snapshot_file = run/'00_PREP/steering_before.json'

    def rules(iface):
        text = subprocess.check_output(['ethtool','-n',iface],text=True)
        return text, {int(v) for v in re.findall(r'^Filter:\s*(\d+)',text,re.M)}

    def feature(iface):
        text = subprocess.check_output(['ethtool','-k',iface],text=True)
        return re.search(r'^ntuple-filters:\s*(on|off)',text,re.M).group(1)

    if args.operation == 'restore' and not snapshot_file.exists():
        return
    if snapshot_file.exists():
        original = json.loads(snapshot_file.read_text())
    else:
        original = {}
        for port in args.port:
            iface,subnet = port.split('|')[:2]
            text,existing = rules(iface)
            locations = set(range(args.loc_base,args.loc_base+args.fanout))
            if existing & locations:
                raise ValueError('Steering locations are occupied: '+iface)
            original[iface] = dict(feature=feature(iface),rules=text,existing=sorted(existing),
                irq_ids=sorted(p.name for p in pathlib.Path('/sys/class/net/'+iface+'/device/msi_irqs').iterdir()),
                plan=[dict(loc=args.loc_base+i,source='192.168.%s.%s' % (subnet,args.source_first+i*args.alias_stride),
                           target='192.168.%s.%s' % (subnet,args.target_suffix),queue=i%args.queues)
                      for i in range(args.fanout)])
        snapshot_file.write_text(json.dumps(original,indent=2)+'\n')
    applied = {}
    for iface,state in original.items():
        text,existing = rules(iface)
        if args.operation == 'restore':
            for flow in state['plan']:
                if flow['loc'] in existing:
                    subprocess.check_call(['ethtool','-N',iface,'delete',str(flow['loc'])])
            subprocess.check_call(['ethtool','-K',iface,'ntuple',state['feature']])
            text,current = rules(iface)
            if current != set(state['existing']) or feature(iface) != state['feature']:
                raise ValueError('Steering restore mismatch: '+iface)
        else:
            subprocess.check_call(['ethtool','-K',iface,'ntuple','on'])
            for flow in state['plan']:
                if flow['loc'] in existing:
                    continue
                subprocess.check_call(['ethtool','-N',iface,'flow-type','ip4',
                    'src-ip',flow['source'],'dst-ip',flow['target'],
                    'action',str(flow['queue']),'loc',str(flow['loc'])])
            text,current = rules(iface)
            if not {p['loc'] for p in state['plan']} <= current:
                raise ValueError('Missing steering rule: '+iface)
            ids=sorted(p.name for p in pathlib.Path('/sys/class/net/'+iface+'/device/msi_irqs').iterdir())
            if ids != state['irq_ids']:
                raise ValueError('Steering changed IRQ identities: '+iface)
        applied[iface] = text
    name='steering_restore.json' if args.operation=='restore' else 'steering_applied_%d.json' % time.time_ns()
    (run/'00_PREP'/name).write_text(json.dumps(applied,indent=2)+'\n')


def run_batch(args):
    out = pathlib.Path(args.output)
    out.mkdir(parents=True, exist_ok=False)
    (out/'worker.pid').write_text(str(os.getpid())+'\n')
    children = []

    def cleanup(signum=None, frame=None):
        for item in children:
            if item['process'].poll() is None:
                try:
                    os.killpg(item['process'].pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
        if signum is not None:
            raise SystemExit(128+signum)

    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, cleanup)
    plans = []
    for port in args.port:
        iface, subnet, app, node, server, listener = port.split('|')
        app_cpus, server_cpus = cpu_list(app), cpu_list(server)
        for index in range(args.streams):
            local_cpu = app_cpus[index % len(app_cpus)]
            remote_cpu = server_cpus[index % len(server_cpus)]
            if args.fanout and (args.protocol == 'UDP_STREAM' or args.tcp_fanout):
                src_suffix = args.source_first + (index % args.fanout)*args.alias_stride
                dst_suffix = args.target_suffix
                if args.target_fanout:
                    dst_suffix = args.target_first + (index % args.fanout)*args.alias_stride
            else:
                src_suffix, dst_suffix = args.source_suffix, args.target_suffix
            source = '192.168.%s.%s' % (subnet, src_suffix)
            target = '192.168.%s.%s' % (subnet, dst_suffix)
            command = ['numactl', '--physcpubind='+str(local_cpu),
                       '--membind='+node, args.binary+'/netperf',
                       '-t', args.protocol, '-H', target, '-L', source,
                       '-p', listener, '-l', str(args.duration), '-f', 'm',
                       '-T', '%s,%s' % (local_cpu, remote_cpu)]
            if args.buffer_width:
                if not re.fullmatch(r'[1-9][0-9]*(,[1-9][0-9]*)?', args.buffer_width):
                    raise ValueError('Invalid netperf buffer width')
                command += ['-W', args.buffer_width]
            if args.netns_prefix:
                command = ['ip','netns','exec',args.netns_prefix+iface]+command
            if args.protocol == 'UDP_STREAM':
                command += ['-s', str(args.start_delay)]
            if args.protocol == 'UDP_STREAM' and args.target_mbps and args.pacing != 'kernel':
                if args.pacing == 'timer':
                    tick_us = 1000000 // os.sysconf('SC_CLK_TCK')
                    first_tick = max(1, math.ceil(args.timer_min_us/tick_us))
                    for ticks in range(first_tick, max(21, first_tick+1)):
                        interval = ticks*tick_us
                        burst = int(args.target_mbps*interval/(args.streams*args.size*8))
                        actual = burst*args.streams*args.size*8/interval
                        if burst > 0 and actual >= args.pacing_floor:
                            break
                    else:
                        raise ValueError('No timer pacing point within the configured target')
                else:
                    burst = max(1, args.burst_bytes // args.size)
                    interval = math.ceil(burst*args.size*8*args.streams/args.target_mbps)
                command += ['-b', str(burst), '-w', str(interval)+'u']
            command += ['--', '-m', str(args.size), '-s', args.send_buffer, '-S', '16M',
                        '-L', source, '-H', target]
            if args.protocol == 'UDP_STREAM' and args.data_port_base:
                command += ['-P', '%s,%s' % (args.data_port_base+index,args.data_port_base+1000+index)]
            if args.protocol == 'TCP_STREAM':
                command += ['-M', str(args.size)]
            elif args.connected:
                command += ['-n']
                if args.remote_connected:
                    command += ['-N']
            log = out/('%s_s%02d.log' % (iface, index+1))
            plans.append(dict(iface=iface, stream=index+1, command=command,
                              log=str(log), cpu=local_cpu, server_cpu=remote_cpu))
    (out/'commands.json').write_text(json.dumps(plans, indent=2)+'\n')
    time.sleep(max(0, args.start_epoch-time.time()))
    namespaces = [args.netns_prefix+p.split('|')[0] for p in args.port] if args.netns_prefix else ['']
    snmp_before, netns_before = namespace_counters(namespaces)
    qdisc_before = qdisc_snapshot({p.split('|')[0] for p in args.port})
    launched = time.time()
    failure = None
    try:
        for plan in plans:
            handle = open(plan['log'], 'w')
            process = subprocess.Popen(plan['command'], stdout=handle,
                                       stderr=subprocess.STDOUT, start_new_session=True)
            children.append(dict(plan=plan, handle=handle, process=process,
                                 launched=time.time()))
        deadline = time.monotonic()+args.duration+20
        for item in children:
            item['process'].wait(timeout=max(1, deadline-time.monotonic()))
    except (subprocess.TimeoutExpired, OSError) as error:
        failure = str(error)
    finally:
        cleanup()
        for item in children:
            item['process'].wait(timeout=5)
            item['handle'].close()
    flows, ports = [], {}
    for item in children:
        flow = dict(item['plan'], exit_code=item['process'].returncode,
                    launched=item['launched'])
        try:
            flow.update(parse_netperf(pathlib.Path(flow['log']).read_text(), args.protocol))
        except (ValueError, OSError) as error:
            flow.update(mbps=0, lost=0, errors=1, extra=0, sent=0, received=0,
                        parse_error=str(error))
        flow['ok'] = flow['exit_code'] == 0 and flow['errors'] == 0
        flows.append(flow)
        port = ports.setdefault(flow['iface'], dict(mbps=0, lost=0, extra=0,
                                errors=0, sent=0, received=0, failed_flows=0))
        for field in ('mbps', 'lost', 'extra', 'errors', 'sent', 'received'):
            port[field] += flow[field]
        port['failed_flows'] += not flow['ok']
    snmp_after, netns_after = namespace_counters(namespaces)
    result = dict(protocol=args.protocol, size=args.size, streams=args.streams,
                  scheduled_start=args.start_epoch, launched=launched,
                  completed=time.time(), ports=ports, flows=flows, failure=failure,
                  snmp_before=snmp_before, snmp_after=snmp_after,
                  netns_snmp_before=netns_before, netns_snmp_after=netns_after,
                  qdisc_before=qdisc_before, qdisc_after=qdisc_snapshot(ports))
    (out/'result.json').write_text(json.dumps(result, indent=2)+'\n')
    return 0 if failure is None and all(flow['ok'] for flow in flows) else 1


def sar_result(args):
    values = []
    base_date = dt.datetime.fromtimestamp(args.start).date()
    for line in pathlib.Path(args.log).read_text().splitlines():
        fields = line.split()
        if not fields or not re.fullmatch(r'\d\d:\d\d:\d\d', fields[0]):
            continue
        if args.iface not in fields:
            continue
        index = fields.index(args.iface)
        clock = fields[0]
        if len(fields) > 1 and fields[1] in ('AM', 'PM'):
            clock = dt.datetime.strptime(clock+' '+fields[1], '%I:%M:%S %p').strftime('%H:%M:%S')
        stamp = dt.datetime.combine(base_date, dt.time.fromisoformat(clock)).timestamp()
        if stamp < args.start-43200:
            stamp += 86400
        if stamp-args.interval < args.start or stamp > args.end:
            continue
        rx, tx = float(fields[index+3]), float(fields[index+4])
        kbps = tx if args.direction == 'tx' else rx
        values.append(dict(timestamp=stamp, mbps=kbps*1024*8/1000000))
    mean = sum(v['mbps'] for v in values)/len(values) if values else 0
    result = dict(window_start=args.start, window_end=args.end, samples=values,
                  mean_mbps=mean, min_mbps=min((v['mbps'] for v in values), default=0),
                  verdict='NO_DATA' if not values else ('PASS' if mean >= args.threshold else 'FAIL'))
    if args.json_output:
        pathlib.Path(args.json_output).write_text(json.dumps(result, indent=2)+'\n')
    print('%.1f %s' % (mean, result['verdict']))


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest='action', required=True)
    run = sub.add_parser('run')
    for name in ('output', 'binary', 'protocol'):
        run.add_argument('--'+name, required=True)
    run.add_argument('--port', action='append', required=True)
    for name, default in [('size',0),('streams',8),('duration',30),('fanout',8),
                          ('source-first',1),('target-first',65),('source-suffix',193),
                          ('target-suffix',134),('target-mbps',23300),('burst-bytes',32768),
                          ('connected',1)]:
        run.add_argument('--'+name, type=int, default=default)
    run.add_argument('--start-epoch', type=float, required=True)
    run.add_argument('--pacing', choices=('spin','timer','kernel'), default='spin')
    run.add_argument('--pacing-floor', type=int, default=23000)
    run.add_argument('--start-delay', type=int, default=1)
    run.add_argument('--alias-stride', type=int, default=1)
    run.add_argument('--target-fanout', type=int, default=0)
    run.add_argument('--netns-prefix', default='')
    run.add_argument('--remote-connected', type=int, default=1)
    run.add_argument('--send-buffer', default='16M')
    run.add_argument('--buffer-width', default='')
    run.add_argument('--data-port-base', type=int, default=0)
    run.add_argument('--tcp-fanout', type=int, default=0)
    run.add_argument('--timer-min-us', type=int, default=0)
    netns = sub.add_parser('namespace')
    netns.add_argument('--action', dest='operation', choices=('apply','mtu','restore'), required=True)
    netns.add_argument('--run-dir', required=True)
    netns.add_argument('--port', action='append', default=[])
    netns.add_argument('--prefix', default='cx6perf_')
    netns.add_argument('--mtu', type=int)
    netns.add_argument('--link-type', choices=('ipvlan','macvlan'), default='ipvlan')
    sar = sub.add_parser('sar')
    for name in ('log','iface','direction'):
        sar.add_argument('--'+name, required=True)
    for name in ('start','end','threshold'):
        sar.add_argument('--'+name, required=True, type=float)
    sar.add_argument('--interval', default=2, type=int)
    sar.add_argument('--json-output')
    neigh = sub.add_parser('neighbours')
    neigh.add_argument('--action', dest='operation', choices=('apply','restore'), required=True)
    neigh.add_argument('--run-dir', required=True)
    neigh.add_argument('--port', action='append', default=[])
    neigh.add_argument('--target-suffix', type=int)
    neigh.add_argument('--target-first', type=int)
    neigh.add_argument('--fanout', type=int)
    neigh.add_argument('--alias-stride', type=int, default=1)
    qdisc = sub.add_parser('qdisc')
    qdisc.add_argument('--action', dest='operation', choices=('apply','restore'), required=True)
    qdisc.add_argument('--run-dir', required=True)
    qdisc.add_argument('--port', action='append', default=[])
    qdisc.add_argument('--limit', type=int, default=262144)
    qdisc.add_argument('--flow-limit', type=int, default=32768)
    qdisc.add_argument('--protocol', default='TCP_STREAM')
    qdisc.add_argument('--size', type=int, default=2048)
    qdisc.add_argument('--mtu', type=int, default=1500)
    qdisc.add_argument('--streams', type=int, default=64)
    qdisc.add_argument('--payload-mbps', type=int, default=23200)
    qdisc.add_argument('--pacing', choices=('kernel','spin','timer'), default='kernel')
    qdisc.add_argument('--strict-udp', type=int, default=0)
    qdisc.add_argument('--memory-limit', type=int, default=134217728)
    qdisc.add_argument('--target-us', type=int, default=50000)
    qdisc.add_argument('--interval-us', type=int, default=500000)
    steering = sub.add_parser('steering')
    steering.add_argument('--action', dest='operation', choices=('apply','restore'), required=True)
    steering.add_argument('--run-dir', required=True)
    steering.add_argument('--port', action='append', default=[])
    for name,default in [('source-first',1),('target-suffix',134),('fanout',64),('alias-stride',1),('queues',24),('loc-base',0)]:
        steering.add_argument('--'+name,type=int,default=default)
    args = parser.parse_args()
    if args.action == 'run':
        return run_batch(args)
    if args.action == 'sar':
        return sar_result(args)
    if args.action == 'qdisc':
        return tune_qdisc(args)
    if args.action == 'steering':
        return steer_flows(args)
    if args.action == 'namespace':
        return port_namespaces(args)
    return neighbours(args)


if __name__ == '__main__':
    raise SystemExit(main())
