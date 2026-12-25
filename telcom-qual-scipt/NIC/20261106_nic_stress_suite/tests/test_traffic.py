import os
import sys
import tempfile
import time
import unittest

LIB_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "lib"))
if LIB_DIR not in sys.path:
    sys.path.insert(0, LIB_DIR)

import traffic


class TrafficParserTests(unittest.TestCase):
    def test_synchronized_iperf_native_sum_count_format(self):
        samples=traffic.parse_iperf_samples('[SUM-16] 0.00-2.00 sec 10 GBytes 47.0 Gbits/sec\n[SUM-16] 2.00-4.00 sec 10 GBytes 46.9 Gbits/sec\n',30)
        self.assertEqual([x['gbps'] for x in samples],[47.0,46.9])

    def test_zero_throughput_interval_is_retained(self):
        samples=traffic.parse_iperf_samples('[SUM-4] 0.00-2.00 sec 0 Bytes 0.0 bits/sec\n',30)
        self.assertEqual(samples[0]['gbps'],0.0)
    def test_iperf_prefers_sum_and_drops_whole_run_summary(self):
        output = """\
[  5] 0.00-1.00 sec 1.10 GBytes 9.44 Gbits/sec
[  6] 0.00-1.00 sec 0.70 GBytes 6.01 Gbits/sec
[SUM] 0.00-1.00 sec 1.80 GBytes 15.45 Gbits/sec
[  5] 1.00-2.00 sec 1.10 GBytes 9.44 Gbits/sec
[  6] 1.00-2.00 sec 0.70 GBytes 6.01 Gbits/sec
[SUM] 0.00-2.00 sec 3.60 GBytes 30.90 Gbits/sec
[SUM] 0.00-2.00 sec 3.60 GBytes 30.90 Gbits/sec receiver
"""
        samples = traffic.parse_iperf_samples(output, duration_seconds=2)
        self.assertEqual(len(samples), 2)
        self.assertAlmostEqual(samples[0]["gbps"], 15.45)
        self.assertAlmostEqual(samples[1]["gbps"], 9.44 + 6.01)

    def test_rdma_report_gbits_rows(self):
        reports = traffic.parse_rdma_reports(
            "#bytes #iterations BW peak[Gb/sec] BW average[Gb/sec]\n65536 1000 99.8 97.4\n"
        )
        self.assertEqual(reports, [{"bytes": 65536, "iterations": 1000, "peak_gbps": 99.8, "avg_gbps": 97.4}])


@unittest.skipUnless(os.name == "posix", "traffic process-group lifecycle requires Linux/POSIX")
class TrafficLifecycleTests(unittest.TestCase):
    def test_clean_exit_before_requested_duration_fails(self):
        with tempfile.TemporaryDirectory(prefix='traffic-early-exit-') as run_dir:
            req=self._request(run_dir,'early-token')
            req['jobs']=[{'id':'early','argv':[sys.executable,'-c',"print('[SUM] 0.00-2.00 sec 10 GBytes 47.0 Gbits/sec', flush=True)"],'duration_seconds':10,'kind':'iperf','iface':'lo'}]
            self.assertTrue(traffic.start(req).get('ok'))
            state=self._wait_for_phase(run_dir,'early-token','FAILED')
            self.assertEqual(state['jobs'][0]['exit_code'],0)
            self.assertIn('before requested duration',state['jobs'][0]['reason'])
    def _request(self, run_dir, token, lease_seconds=60):
        return {
            "run_dir": os.path.abspath(run_dir),
            "token": token,
            "lease_seconds": lease_seconds,
            "jobs": [
                {
                    "id": "sleep",
                    "argv": [sys.executable, "-c", "import time; print('owned-child', flush=True); time.sleep(60)"],
                    "duration_seconds": 60,
                    "kind": "listener",
                    "iface": "lo",
                }
            ],
        }

    def _wait_for_phase(self, run_dir, token, expected, timeout=8):
        end = time.time() + timeout
        latest = None
        while time.time() < end:
            latest = traffic.status({"run_dir": os.path.abspath(run_dir), "token": token})
            if latest.get("phase") == expected:
                return latest
            time.sleep(0.1)
        self.fail("timed out waiting for {} (last state: {!r})".format(expected, latest))

    def test_stop_cleans_verified_child(self):
        with tempfile.TemporaryDirectory(prefix="traffic-test-") as run_dir:
            req = self._request(run_dir, "stop-token")
            started = traffic.start(req)
            self.assertTrue(started.get("ok"), started)
            running = self._wait_for_phase(run_dir, "stop-token", "RUNNING")
            job = next(item for item in running["jobs"] if item["id"] == "sleep")
            self.assertIsNotNone(job["pid"])

            stopped = traffic.stop({"run_dir": os.path.abspath(run_dir), "token": "stop-token", "grace_seconds": 5})
            self.assertEqual(stopped["phase"], "INTERRUPTED")
            stopped_job = next(item for item in stopped["jobs"] if item["id"] == "sleep")
            self.assertIn("owned-child", stopped_job["log_tail"])
            self.assertFalse(traffic._record_matches(job))

    def test_expired_lease_cleans_verified_child(self):
        with tempfile.TemporaryDirectory(prefix="traffic-lease-test-") as run_dir:
            req = self._request(run_dir, "lease-token", lease_seconds=0.8)
            started = traffic.start(req)
            self.assertTrue(started.get("ok"), started)
            stopped = self._wait_for_phase(run_dir, "lease-token", "INTERRUPTED", timeout=8)
            self.assertEqual(stopped.get("reason"), "lease_expired")
            job = next(item for item in stopped["jobs"] if item["id"] == "sleep")
            self.assertFalse(traffic._record_matches(job))


if __name__ == "__main__":
    unittest.main()
