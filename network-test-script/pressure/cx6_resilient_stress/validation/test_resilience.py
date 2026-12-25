import json
import pathlib
import sys
import tempfile
import types
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from lib.resilience import independent_requests, monitoring_failed, poll_observations
from lib.transport import Endpoint, TransportUnavailable


class ResilienceTests(unittest.TestCase):
    def test_lease_covers_local_workload_and_monitor_duration(self):
        for seconds in (120, 86400, 172800):
            r=independent_requests({'peer':{'token':'owned'}},seconds)
            self.assertGreater(r['peer']['lease_seconds'],seconds+900)
            self.assertEqual(r['peer']['token'],'owned')

    def test_control_failure_does_not_call_stop_or_restart(self):
        calls=[]
        state={'peer':{'ok':True,'phase':'RUNNING'}}
        monitor={'peer':{'ok':True,'state':{'phase':'RUNNING'}}}
        def both(action,req):
            calls.append(action)
            if len(calls)<3:raise TransportUnavailable('injected disconnect')
            return state if action=='traffic.status' else monitor
        runner=types.SimpleNamespace(both=both,cfg={'control_retry_seconds':0})
        with tempfile.TemporaryDirectory() as path, mock.patch('lib.resilience.time.sleep'):
            result=poll_observations(runner,{'peer':{'token':'same'}},pathlib.Path(path))
            events=[json.loads(x) for x in (pathlib.Path(path)/'control_outages.jsonl').read_text().splitlines()]
        self.assertEqual(result,(state,monitor))
        self.assertFalse(any(x.endswith(('.stop','.start')) for x in calls))
        self.assertEqual(events[-1]['event'],'control_recovered')

    def test_agent_errors_are_not_hidden_as_connection_failure(self):
        p=types.SimpleNamespace(returncode=1,stdout='{"status":"ERROR","error":"real agent failure"}',stderr='')
        with mock.patch('lib.transport.subprocess.run',return_value=p) as execute:
            with self.assertRaises(RuntimeError):Endpoint({'local':True},'/pkg').call('traffic.status',{})
        self.assertEqual(execute.call_count,1)

    def test_ssh_connection_failure_retries_and_reuses_control_options(self):
        bad=types.SimpleNamespace(returncode=255,stdout='',stderr='kex_exchange_identification: Connection closed by remote host')
        good=types.SimpleNamespace(returncode=0,stdout='{"ok":true}',stderr='')
        with mock.patch('lib.transport.subprocess.run',side_effect=[bad,good]) as execute, mock.patch('lib.transport.time.sleep'), mock.patch('lib.transport.pathlib.Path.mkdir'):
            result=Endpoint({'address':'192.0.2.1'},'/pkg').call('traffic.status',{})
        self.assertTrue(result['ok'])
        self.assertEqual(execute.call_count,2)
        self.assertIn('ControlMaster=auto',execute.call_args.args[0])

    def test_early_monitor_failure_is_still_failure(self):
        self.assertTrue(monitoring_failed({'peer':{'ok':True,'state':{'phase':'LEASE_EXPIRED'}}},{'peer':{'phase':'RUNNING'}}))

    def test_recovered_completed_workload_allows_completed_monitor(self):
        self.assertFalse(monitoring_failed({'peer':{'ok':True,'state':{'phase':'COMPLETED'}}},{'peer':{'phase':'COMPLETED'}}))


if __name__=='__main__':unittest.main()
