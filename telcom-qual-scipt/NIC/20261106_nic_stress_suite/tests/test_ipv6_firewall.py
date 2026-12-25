"""Scoped IPv6 firewall ownership and actual workload CPU evidence."""
import copy
import json
import pathlib
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from lib import ipv6, traffic
from test_ipv6 import ports


class FakeFirewall:
    def __init__(self, active=True, fail_after=None):
        self.active = active
        self.rules = [{'chain': 'filter_PREROUTING', 'handle': 1, 'expr': [{'drop': None}]},
                      {'chain': 'filter_INPUT', 'handle': 2, 'comment': 'foreign-rule', 'expr': [{'accept': None}]}]
        self.calls = []
        self.inserted = 0
        self.fail_after = fail_after

    def command(self, argv, timeout=20):
        self.calls.append(argv)
        code, output = 0, ''
        if argv[:2] == ['systemctl', 'is-active']:
            code = 0 if self.active else 3
        elif argv[:3] == ['nft', '-j', 'list']:
            output = json.dumps({'nftables': [{'chain': {'name': x}} for x in ('filter_PREROUTING', 'filter_INPUT')]
                                + [{'rule': x} for x in self.rules]})
        elif argv[:3] == ['nft', 'insert', 'rule']:
            if self.fail_after is not None and self.inserted >= self.fail_after:
                code, output = 1, 'injected insert failure'
            else:
                self.inserted += 1
                self.rules.append({'chain': argv[5], 'handle': 10 + self.inserted,
                                   'comment': argv[-1].strip('"'), 'expr': [{'accept': None}]})
        elif argv[:3] == ['nft', 'delete', 'rule']:
            self.rules[:] = [r for r in self.rules if r['handle'] != int(argv[-1])]
        else:
            raise AssertionError('Unexpected firewall command: ' + str(argv))
        return {'argv': argv, 'exit_code': code, 'output': output}


class ScopedFirewallTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.req = {'token': 'TOKEN', 'run_dir': str(pathlib.Path(self.tmp.name) / 'TOKEN'),
                    'role': 'dut', 'expected_serial': 'SERIAL', 'ports': ports(),
                    'settings': {'scoped_firewall': True}}
        self.identity = patch.object(ipv6, '_identity', return_value='SERIAL')
        self.identity.start()

    def tearDown(self):
        self.identity.stop()
        self.tmp.cleanup()

    def test_exact_tuple_rules_and_idempotent_cleanup_preserve_foreign_policy(self):
        fw = FakeFirewall()
        original = copy.deepcopy(fw.rules)
        with patch.object(ipv6, '_cmd', side_effect=fw.command):
            self.assertEqual(ipv6.scoped_firewall_prepare(self.req)['status'], 'READY')
            inserts = [a for a in fw.calls if a[:3] == ['nft', 'insert', 'rule']]
            self.assertEqual(len(inserts), 8)
            for a in inserts:
                self.assertIn('iifname', a)
                self.assertEqual(a[a.index('tcp') + 1], 'dport')
                self.assertIn('saddr', a)
                self.assertIn('daddr', a)
                self.assertIn('nic_stress_ipv6:TOKEN', a[-1])
            self.assertEqual(ipv6.scoped_firewall_restore(self.req)['status'], 'RESTORED')
            self.assertEqual(ipv6.scoped_firewall_restore(self.req)['status'], 'RESTORED')
        self.assertEqual(fw.rules, original)

    def test_peer_ack_rules_match_server_source_ports(self):
        fw = FakeFirewall()
        with patch.object(ipv6, '_cmd', side_effect=fw.command):
            ipv6.scoped_firewall_prepare(dict(self.req, role='peer'))
        self.assertTrue(all(a[a.index('tcp') + 1] == 'sport' for a in fw.calls if a[:3] == ['nft', 'insert', 'rule']))

    def test_partial_failure_keeps_recoverable_ownership_state(self):
        fw = FakeFirewall(fail_after=3)
        original = copy.deepcopy(fw.rules)
        with patch.object(ipv6, '_cmd', side_effect=fw.command):
            with self.assertRaisesRegex(RuntimeError, 'injected'):
                ipv6.scoped_firewall_prepare(self.req)
            self.assertEqual(ipv6.scoped_firewall_restore(self.req)['status'], 'RESTORED')
        self.assertEqual(fw.rules, original)

    def test_inactive_or_disabled_mode_does_not_touch_nft(self):
        fw = FakeFirewall(active=False)
        with patch.object(ipv6, '_cmd', side_effect=fw.command):
            self.assertEqual(ipv6.scoped_firewall_prepare(self.req)['mode'], 'firewalld_inactive')
            self.assertEqual(ipv6.scoped_firewall_restore(self.req)['status'], 'RESTORED')
        self.assertFalse(any(a[0] == 'nft' for a in fw.calls))

    def test_foreign_serial_refuses_cleanup_and_missing_state_is_not_success(self):
        fw = FakeFirewall()
        with patch.object(ipv6, '_cmd', side_effect=fw.command):
            ipv6.scoped_firewall_prepare(self.req)
            with patch.object(ipv6, '_identity', return_value='OTHER'):
                with self.assertRaisesRegex(RuntimeError, 'ownership'):
                    ipv6.scoped_firewall_restore(self.req)
        other = dict(self.req, token='OTHER_TOKEN', run_dir=str(pathlib.Path(self.tmp.name) / 'OTHER_TOKEN'), require_state=True)
        self.assertEqual(ipv6.scoped_firewall_restore(other)['status'], 'RESTORE_FAILED')


class WorkloadCpuTests(unittest.TestCase):
    def test_live_threads_are_measured_and_escaped_masks_are_rejected(self):
        for escaped in (False, True):
            with self.subTest(escaped=escaped), tempfile.TemporaryDirectory() as folder:
                root = pathlib.Path(folder) / 'TOKEN'
                root.mkdir()
                ps = ports()
                for p in ps:
                    p['binding'] = {'app_cpus': '0-3', 'mem_node': 0}
                state = {'token': 'TOKEN', 'jobs': [{'id': p['id'], 'pid': 1000+i} for i, p in enumerate(ps)]}
                (root / traffic._STATE_NAME).write_text(json.dumps(state))
                calls = [0]
                def snapshot(job):
                    calls[0] += 1
                    return {'id': job['id'], 'pid': job['pid'], 'threads': [
                        {'tid': job['pid'], 'allowed_cpus': '8' if escaped else '0-3',
                         'current_cpu': 8 if escaped else 1, 'cpu_ticks': calls[0]}], 'numa_maps': ['bind:0']}
                with patch.object(ipv6, '_identity', return_value='SERIAL'), patch.object(ipv6, '_job_cpu_snapshot', side_effect=snapshot), patch.object(ipv6.time, 'sleep'), patch.object(ipv6.time, 'monotonic', side_effect=[0, 0.25]):
                    result = ipv6.observe_affinity({'token': 'TOKEN', 'run_dir': str(root), 'ports': ps})
                self.assertEqual(result['status'], 'INCOMPLETE' if escaped else 'VERIFIED')
                self.assertIsNotNone(result['jobs'][0]['threads'][0]['cpu_percent'])

    def test_reused_pid_is_never_observed(self):
        with patch.object(traffic, '_record_matches', return_value=False):
            self.assertIsNone(ipv6._job_cpu_snapshot({'pid': 1, 'start_ticks': 2, 'pgid': 1}))


if __name__ == '__main__':
    unittest.main()
