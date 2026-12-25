"""IPv6 configuration and restoration regression tests without real NIC writes."""
import copy
import json
import pathlib
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from lib import common, ipv6, traffic
try:
    import controller
except ImportError:
    controller = None


def ports():
    return [{'id': 'port'+str(i), 'iface': 'test'+str(i),
             'address': 'fd42:7447:25:'+str(230+i)+'::193/64',
             'peer_ip': 'fd42:7447:25:'+str(230+i)+'::134',
             'expected_mac': '02:00:00:00:00:01', 'peer_mac': '02:00:00:00:00:02',
             'expected_bdf': '0000:01:00.0', 'tcp_port': 24840+i} for i in range(4)]


class FakePorts:
    def __init__(self):
        self.rows = {p['iface']: {'ifname': p['iface'], 'mtu': 1500, 'flags': ['UP'], 'addr_info': [
            {'family': 'inet', 'local': '192.0.2.'+str(i+1), 'prefixlen': 24}]} for i,p in enumerate(ports())}
        self.rings = {p['iface']: {'maximum': {'rx': 8192, 'tx': 8192}, 'current': {'rx': 1024, 'tx': 1024}} for p in ports()}
        self.pauses = {p['iface']: {'autonegotiate': 'off', 'rx': 'on', 'tx': 'on'} for p in ports()}
        self.failure = None
        self.commands = []

    def snapshot(self, p, row):
        name = p['iface']
        return copy.deepcopy({'mtu': row['mtu'], 'up': 'UP' in row['flags'], 'addresses': row['addr_info'],
                              'ring': self.rings[name], 'pause': self.pauses[name], 'disable_ipv6': '0'})

    def cmd(self, argv, timeout=20):
        self.commands.append(argv)
        if self.failure and self.failure(argv):
            return {'argv': argv, 'exit_code': 1, 'output': 'injected setup failure'}
        if argv[:2] == ['ethtool', '-G']:
            self.rings[argv[2]]['current'] = {'rx': int(argv[4]), 'tx': int(argv[6])}
        elif argv[:2] == ['ethtool', '-A']:
            for key in ('autoneg', 'rx', 'tx'):
                if key in argv:
                    self.pauses[argv[2]]['autonegotiate' if key=='autoneg' else key] = argv[argv.index(key)+1]
        elif argv[:3] == ['ip', 'link', 'set']:
            name = argv[4]
            if 'mtu' in argv:
                self.rows[name]['mtu'] = int(argv[-1])
            elif argv[-1] == 'up':
                self.rows[name]['flags'] = ['UP']
            else:
                self.rows[name]['flags'] = []
        elif argv[:3] == ['ip', '-6', 'address']:
            address, prefix = argv[4].split('/')
            values = self.rows[argv[-1]]['addr_info']
            if argv[3] == 'add':
                values.append({'family':'inet6','local':address,'prefixlen':int(prefix)})
            else:
                values[:] = [x for x in values if x['local'] != address]
        return {'argv': argv, 'exit_code': 0, 'output': ''}


class IPv6SetupTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.req = {'token':'TOKEN','run_dir':str(pathlib.Path(self.tmp.name)/'TOKEN'),
                    'ports':ports(),'expected_serial':'SERIAL','settings':{},'management_interfaces':['mgmt']}
        self.fake = FakePorts()
        self.patches = [patch.object(ipv6,'_links',side_effect=lambda:copy.deepcopy(self.fake.rows)),
                        patch.object(ipv6,'_guard_port'),patch.object(ipv6,'_identity',return_value='SERIAL'),
                        patch.object(ipv6,'_snapshot',side_effect=self.fake.snapshot),
                        patch.object(ipv6,'_cmd',side_effect=self.fake.cmd),
                        patch.object(ipv6,'precheck',side_effect=lambda req:{'serial':'SERIAL','interfaces':{p['iface']:self.fake.snapshot(p,self.fake.rows[p['iface']]) for p in req['ports']}})]
        for p in self.patches:p.start()

    def tearDown(self):
        for p in reversed(self.patches):p.stop()
        self.tmp.cleanup()

    def test_prepare_restore_preserves_existing_addresses_and_is_idempotent(self):
        p=self.req['ports'][0]
        address=p['address'].split('/')[0]
        self.fake.rows[p['iface']]['addr_info'].append({'family':'inet6','local':address,'prefixlen':64})
        before=copy.deepcopy(self.fake.rows)
        self.assertEqual(ipv6.prepare(self.req)['status'],'READY')
        self.assertEqual(ipv6.restore(self.req)['status'],'RESTORED')
        self.assertEqual(self.fake.rows,before)
        self.assertEqual(ipv6.restore(self.req)['status'],'RESTORED')
        self.assertFalse(any(a[:4]==['ip','-6','address','del'] and a[4]==p['address'] for a in self.fake.commands))

    def test_partial_setup_failure_restores_every_port(self):
        before=copy.deepcopy(self.fake.rows)
        self.fake.failure=lambda a:a[:3]==['ethtool','-G','test1'] and a[4]=='8192'
        with self.assertRaisesRegex(RuntimeError,'injected'):ipv6.prepare(self.req)
        self.fake.failure=None
        self.assertEqual(ipv6.restore(self.req)['status'],'RESTORED')
        self.assertEqual(self.fake.rows,before)
        self.assertTrue(all(v['current']=={'rx':1024,'tx':1024} for v in self.fake.rings.values()))

    def test_dad_failure_has_recoverable_saved_state(self):
        before=copy.deepcopy(self.fake.rows)
        with patch.object(ipv6,'wait_dad',side_effect=RuntimeError('DAD failed')):
            with self.assertRaisesRegex(RuntimeError,'DAD failed'):ipv6.prepare(self.req)
        self.assertEqual(ipv6.restore(self.req)['status'],'RESTORED')
        self.assertEqual(self.fake.rows,before)

    def test_saved_identity_prevents_foreign_restore(self):
        ipv6.prepare(self.req)
        with patch.object(ipv6,'_identity',return_value='OTHER'):
            with self.assertRaisesRegex(RuntimeError,'ownership'):ipv6.restore(self.req)

    def test_missing_state_is_not_claimed_recoverable(self):
        result=ipv6.restore(dict(self.req,require_state=True))
        self.assertEqual(result['status'],'RESTORE_FAILED')


class IPv6ValidationTests(unittest.TestCase):
    def test_management_interface_and_shared_prefix_are_rejected(self):
        ps=ports()
        with self.assertRaises(ValueError):ipv6.validate_ports({'ports':ps,'management_interfaces':['test0']})
        ps[1]['address']=ps[0]['address'].replace('::193','::194');ps[1]['peer_ip']=ps[0]['peer_ip']
        with self.assertRaisesRegex(ValueError,'distinct'):ipv6.validate_ports({'ports':ps})

    def test_wrong_peer_network_and_ipv4_are_rejected(self):
        ps=ports();ps[0]['peer_ip']='fd00::1'
        with self.assertRaises(ValueError):ipv6.validate_ports({'ports':ps})
        ps=ports();ps[0]['address']='192.0.2.1/24'
        with self.assertRaises(ValueError):ipv6.validate_ports({'ports':ps})

    def test_ring_pause_parsing_does_not_use_maximum_as_current(self):
        ring=ipv6.parse_ring('Pre-set maximums:\nRX: 8192\nTX: 8192\nCurrent hardware settings:\nRX: 1024\nTX: 1024\n')
        self.assertEqual(ring['current'],{'rx':1024,'tx':1024})
        self.assertEqual(ipv6.parse_pause('Autonegotiate: off\nRX: on\nTX: off\n')['rx'],'on')
        with self.assertRaises(ValueError):ipv6.parse_ring('not available')

    def test_dadfailed_and_tentative_are_not_ready(self):
        ps=ports()[:1];a=ps[0]['address'].split('/')[0]
        for flag in ('dadfailed','tentative'):
            with self.subTest(flag=flag),patch.object(ipv6,'_links',return_value={'test0':{'addr_info':[{'local':a,flag:True}]}}),patch.object(ipv6.time,'monotonic',side_effect=[0,20]):
                with self.assertRaises(RuntimeError):ipv6.wait_dad(ps,1)

    def test_listener_requires_correct_ipv6_address_port_and_pid(self):
        output='LISTEN 0 4096 [fd42::193]:24840 [::]:* users:(("iperf2",pid=321,fd=3))\n'
        with patch.object(ipv6,'_ok',return_value={'exit_code':0,'output':output}):
            self.assertEqual(ipv6.listeners({'listeners':[{'address':'fd42::193','port':24840,'pid':321}]})['status'],'READY')
        with patch.object(ipv6,'_ok',return_value={'exit_code':0,'output':output}),patch.object(ipv6.time,'monotonic',side_effect=[0,20]):
            with self.assertRaises(RuntimeError):ipv6.listeners({'listeners':[{'address':'fd42::193','port':24840,'pid':999}]})

    def test_required_mlxlink_failure_is_incomplete(self):
        with tempfile.TemporaryDirectory() as d,patch.object(ipv6,'_cmd',return_value={'exit_code':1,'output':'missing','argv':['mlxlink']}):
            result=ipv6.collect({'token':'TOKEN','run_dir':str(pathlib.Path(d)/'TOKEN'),'ports':ports()})
            self.assertEqual(result['status'],'INCOMPLETE')

    def test_sum_streams_and_final_summary_are_not_double_counted(self):
        text='[ 1] 0.0-2.0 sec 1 GBytes 4 Gbits/sec\n[ 2] 0.0-2.0 sec 1 GBytes 4 Gbits/sec\n[SUM-8] 0.0-2.0 sec 2 GBytes 8 Gbits/sec\n[SUM-8] 2.0-4.0 sec 0 GBytes 0 Gbits/sec\n[SUM-8] 0.0-4.0 sec 2 GBytes 4 Gbits/sec\n'
        values=traffic.parse_iperf_samples(text,4)
        self.assertEqual([x['gbps'] for x in values],[8,0])

    def test_ipv6_firewall_existing_rules_are_preserved_and_absence_is_idempotent(self):
        for active,existing in ((False,False),(True,True),(True,False)):
            calls=[]
            def command(a):
                calls.append(a)
                code=0
                if a[:2]==['systemctl','is-active']:code=0 if active else 3
                if any(x.startswith('--query-rich-rule') for x in a):code=0 if existing else 1
                return {'argv':a,'exit_code':code,'output':'public\n' if any(x.startswith('--get-zone') for x in a) else ''}
            with self.subTest(active=active,existing=existing),tempfile.TemporaryDirectory() as d,patch.object(common,'command',side_effect=command):
                req={'token':'TOKEN','run_dir':str(pathlib.Path(d)/'TOKEN'),'pairs':[{'iface':'test0','peer_ip':'fd42::134','port':24840,'family':'ipv6'}]}
                prepared=common.firewall_prepare(req)
                self.assertEqual(len(prepared['rules']),int(active and not existing))
                self.assertEqual(common.firewall_restore(req)['status'],'RESTORED')
                self.assertFalse(any(any(x.startswith('--remove-rich-rule') for x in a) for a in calls))
                adds=[x for a in calls for x in a if x.startswith('--add-rich-rule')]
                if adds:self.assertIn('family="ipv6" source address="fd42::134/128"',adds[0])


@unittest.skipIf(controller is None,'Linux controller requires fcntl')
class IPv6ControllerTests(unittest.TestCase):
    def setUp(self):self.cfg=json.loads((ROOT/'profiles/cx6_25g_ipv6.json').read_text())

    def test_selection_precedence_and_short_first_order(self):
        self.assertEqual([x['case'] for x in controller.plan(self.cfg,'formal')],['ipv6_tcp_uni'])
        self.assertEqual([x['case'] for x in controller.plan(self.cfg,'formal',['physical','ipv6_tcp_uni'])],['ipv6_tcp_uni','physical'])
        self.assertEqual(controller.plan(self.cfg,'smoke')[0]['duration_seconds'],30)
        with self.assertRaises(controller.Blocked):controller.plan(self.cfg,'formal',[])
        with self.assertRaises(controller.Blocked):controller.plan(self.cfg,'formal',['typo'])

    def test_ipv6_window_does_not_inherit_the_stress_window(self):
        self.assertEqual(controller.socket_window_args(self.cfg,'ipv6_tcp_uni'),[])
        self.assertEqual(controller.socket_window_args(self.cfg,'physical'),['-w','512k'])
        self.cfg['ipv6']['socket_window']='1M'
        self.assertEqual(controller.socket_window_args(self.cfg,'ipv6_tcp_uni'),['-w','1M'])

    def test_manual_restore_cannot_touch_another_active_runner(self):
        import fcntl
        from types import SimpleNamespace
        with tempfile.TemporaryDirectory() as d:
            lock=pathlib.Path(d)/'target.lock'
            with lock.open('a+') as owner,patch.object(controller,'checks') as check:
                fcntl.flock(owner.fileno(),fcntl.LOCK_EX|fcntl.LOCK_NB)
                with self.assertRaisesRegex(controller.Blocked,'Another NIC runner'):
                    controller.restore_completed({'lock_path':str(lock)}, {}, SimpleNamespace(run=d), {})
                check.assert_not_called()

    def test_targets_keep_original_ipv4_profile_and_require_all_four_ports(self):
        before=copy.deepcopy(self.cfg)
        target=controller.targets(self.cfg,'ipv6_tcp_uni')
        self.assertEqual(self.cfg,before)
        self.assertIn(':',target[0]['dut']['address'])
        self.cfg['ports'].pop()
        with self.assertRaises(controller.Blocked):controller.targets(self.cfg,'ipv6_tcp_uni')

    def test_one_slow_port_is_not_hidden_by_aggregate_and_duration_is_required(self):
        items=controller.targets(self.cfg,'ipv6_tcp_uni')
        jobs=[{'id':p['id'],'phase':'COMPLETED','exit_code':0,'measured_seconds':60,'samples':[{'start_seconds':0,'end_seconds':60,'gbps':20 if i==0 else 25}]} for i,p in enumerate(items)]
        result=controller.evaluate('ipv6_tcp_uni','formal',self.cfg,items,{'jobs':jobs})
        self.assertEqual([r['status'] for r in result],['FAIL','PASS','PASS','PASS'])
        jobs[1]['measured_seconds']=10
        result=controller.evaluate('ipv6_tcp_uni','formal',self.cfg,items,{'jobs':jobs})
        self.assertEqual(result[1]['status'],'BLOCKED')


if __name__=='__main__':unittest.main()
