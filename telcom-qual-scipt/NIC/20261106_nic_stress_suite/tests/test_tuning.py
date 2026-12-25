import json
import subprocess
import tempfile
import unittest
from unittest.mock import patch

try:
    from nic_stress_suite.lib import tuning
except ImportError:
    from lib import tuning


def channel_text(combined, maximum=16, rx=0, tx=0, other=0):
    return (
        "Pre-set maximums:\n"
        "RX: 8\nTX: 8\nOther: 1\nCombined: {}\n"
        "Current hardware settings:\n"
        "RX: {}\nTX: {}\nOther: {}\nCombined: {}\n"
    ).format(maximum, rx, tx, other, combined)


class FakeNICs:
    def __init__(self):
        self.interfaces = {
            "port0": {"mac": "02:00:00:00:00:10", "bdf": "0000:3b:00.0", "master": None},
            "port1": {"mac": "02:00:00:00:00:11", "bdf": "0000:af:00.0", "master": None},
        }
        self.channels = {"port0": 2, "port1": 2}
        self.commands = []
        self.routes = []
        self.fail_set = None

    def read_interface(self, name):
        value = self.interfaces.get(name)
        return dict(value) if value else None

    def run(self, argv):
        argv = list(argv)
        self.commands.append(argv)
        if argv == ["ip", "-j", "route", "show", "default"]:
            return subprocess.CompletedProcess(argv, 0, json.dumps(self.routes), "")
        if len(argv) >= 3 and argv[:2] == ["ethtool", "-l"]:
            name = argv[2]
            if name not in self.channels:
                return subprocess.CompletedProcess(argv, 1, "", "unknown interface")
            return subprocess.CompletedProcess(argv, 0, channel_text(self.channels[name]), "")
        if len(argv) == 5 and argv[:2] == ["ethtool", "-L"] and argv[3] == "combined":
            name, value = argv[2], int(argv[4])
            if name == self.fail_set:
                self.fail_set = None
                return subprocess.CompletedProcess(argv, 1, "", "simulated set failure")
            self.channels[name] = value
            return subprocess.CompletedProcess(argv, 0, "", "")
        return subprocess.CompletedProcess(argv, 0, "", "")


def request(run_dir, interfaces=None, **overrides):
    req = {
        "run_dir": str(run_dir),
        "token": "channel-test-01",
        "interfaces": interfaces or ["port0"],
        "tune": {"combined_channels": 4},
        "management_interfaces": ["mgmt0"],
        "expected_macs": {
            "port0": "02:00:00:00:00:10",
            "port1": "02:00:00:00:00:11",
        },
    }
    req.update(overrides)
    return req


class TuningTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.backend = FakeNICs()
        self.patches = [
            patch.object(tuning, "_run", self.backend.run),
            patch.object(tuning, "_read_interface", self.backend.read_interface),
        ]
        for item in self.patches:
            item.start()
            self.addCleanup(item.stop)

    def test_parser_reads_both_sections(self):
        parsed = tuning.parse_channels(channel_text(6, maximum=32, rx=1, tx=2, other=1))
        self.assertEqual(parsed["maximums"]["Combined"], 32)
        self.assertEqual(parsed["current"], {"RX": 1, "TX": 2, "Other": 1, "Combined": 6})

    def test_management_route_is_blocked_before_any_channel_write(self):
        self.backend.routes = [{"dst": "default", "dev": "port0"}]
        result = tuning.apply(request(self.tempdir.name))

        self.assertEqual(result["status"], "BLOCKED")
        self.assertFalse(any(command[:2] == ["ethtool", "-L"] for command in self.backend.commands))

    def test_state_token_ownership_is_checked_before_restore(self):
        req = request(self.tempdir.name)
        self.assertEqual(tuning.apply(req)["status"], "READY")
        self.assertEqual(self.backend.channels["port0"], 4)

        wrong_owner = dict(req, token="different-token")
        restored = tuning.restore(wrong_owner)
        self.assertEqual(restored["status"], "RESTORE_FAILED")
        self.assertEqual(self.backend.channels["port0"], 4)

    def test_restore_recovers_a_partially_applied_run(self):
        self.backend.fail_set = "port1"
        req = request(self.tempdir.name, interfaces=["port0", "port1"])

        applied = tuning.apply(req)
        self.assertEqual(applied["status"], "BLOCKED")
        self.assertEqual(self.backend.channels, {"port0": 4, "port1": 2})
        with open(applied["state_file"], encoding="utf-8") as stream:
            state = json.load(stream)
        self.assertEqual(state["status"], "PARTIAL")

        restored = tuning.restore(req)
        self.assertEqual(restored["status"], "RESTORED", restored)
        self.assertEqual(self.backend.channels, {"port0": 2, "port1": 2})

    def test_absent_tuning_is_a_noop(self):
        req = request(self.tempdir.name)
        req["tune"] = {}
        result = tuning.apply(req)
        self.assertEqual(result["status"], "READY")
        self.assertFalse(result["changed"])
        self.assertFalse(any(command[:2] == ["ethtool", "-L"] for command in self.backend.commands))


if __name__ == "__main__":
    unittest.main()
