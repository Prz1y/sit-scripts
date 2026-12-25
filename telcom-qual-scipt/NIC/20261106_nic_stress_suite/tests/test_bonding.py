import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

try:
    from nic_stress_suite.lib import bonding
except ImportError:
    from lib import bonding


class FakeBackend:
    def __init__(self):
        self.interfaces = {
            "port0": self._interface("port0", "02:00:00:00:00:10", 9000, True, "0000:3b:00.0", "0000:3b:00", 0),
            "port1": self._interface("port1", "02:00:00:00:00:11", 1500, False, "0000:af:00.0", "0000:af:00", 1),
        }
        self.addresses = {
            "port0": [{"family": "inet", "local": "192.0.2.10", "prefixlen": 24, "scope": "global"}],
            "port1": [],
        }
        self.routes = []
        self.commands = []
        self.fail_master_once = None

    @staticmethod
    def _interface(name, mac, mtu, up, bdf, card_key, ifindex):
        return {
            "name": name,
            "mac": mac,
            "mtu": mtu,
            "up": up,
            "master": None,
            "alias": "",
            "carrier": True,
            "ifindex": str(ifindex),
            "bdf": bdf,
            "card_key": card_key,
            "numa_node": 0 if card_key and card_key.endswith("3b:00") else (1 if card_key else None),
        }

    def read_interface(self, name):
        item = self.interfaces.get(name)
        return dict(item) if item else None

    def __call__(self, argv, timeout=30):
        argv = list(argv)
        self.commands.append(argv)
        if argv[:5] == ["ip", "-j", "route", "show", "default"]:
            return self._result(argv, stdout=json.dumps(self.routes))
        if argv[:4] == ["ip", "-j", "addr", "show"]:
            iface = argv[-1]
            return self._result(argv, stdout=json.dumps([{"addr_info": self.addresses.get(iface, [])}]))

        if argv[:4] == ["ip", "link", "add", "name"]:
            name = argv[4]
            self.interfaces[name] = self._interface(name, "02:00:00:00:ff:01", 1500, False, None, None, 99 + len(self.interfaces))
            self.addresses[name] = []
            return self._result(argv)

        if argv[:3] == ["ip", "link", "set"] and len(argv) >= 5:
            name = argv[4]
            if name not in self.interfaces:
                return self._result(argv, 1, stderr="unknown interface")
            info = self.interfaces[name]
            if "alias" in argv:
                info["alias"] = argv[argv.index("alias") + 1]
            elif "mtu" in argv:
                info["mtu"] = int(argv[argv.index("mtu") + 1])
            elif "address" in argv:
                info["mac"] = argv[argv.index("address") + 1]
            elif "master" in argv:
                master = argv[argv.index("master") + 1]
                if self.fail_master_once == name:
                    self.fail_master_once = None
                    return self._result(argv, 1, stderr="simulated attach failure")
                info["master"] = master
            elif "nomaster" in argv:
                info["master"] = None
            elif "up" in argv:
                info["up"] = True
            elif "down" in argv:
                info["up"] = False
            return self._result(argv)

        if argv[:4] == ["ip", "address", "flush", "dev"]:
            self.addresses[argv[4]] = []
            return self._result(argv)

        if argv[:3] == ["ip", "address", "add"]:
            iface = argv[-1]
            value = argv[3]
            local, prefix = value.split("/", 1)
            self.addresses.setdefault(iface, []).append({
                "family": "inet6" if ":" in local else "inet",
                "local": local,
                "prefixlen": int(prefix),
                "scope": "global",
            })
            return self._result(argv)

        if argv[:4] == ["ip", "link", "delete", "dev"]:
            name = argv[4]
            self.interfaces.pop(name, None)
            self.addresses.pop(name, None)
            return self._result(argv)

        return self._result(argv)

    @staticmethod
    def _result(argv, returncode=0, stdout="", stderr=""):
        return subprocess.CompletedProcess(argv, returncode, stdout, stderr)


def request(tmp_path, **overrides):
    req = {
        "run_dir": str(tmp_path),
        "token": "bond-test-01",
        "mode": 1,
        "bonds": [{
            "name": "nst_bond0",
            "slaves": ["port0", "port1"],
            "address": "192.0.2.1/24",
            "primary": "port0",
            "reference_gbps": 50,
        }],
        "management_interfaces": ["mgmt0"],
        "allowed_interfaces": ["port0", "port1"],
        "miimon": 100,
        "allow_existing_addresses": True,
    }
    req.update(overrides)
    return req


class BondingTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.tmp_path = Path(self.tempdir.name)

    def attach_backend(self, backend):
        self.addCleanup(patch.stopall)
        patch.object(bonding, "_run", backend).start()
        patch.object(bonding, "_read_interface", backend.read_interface).start()

    def test_prepare_verify_restore_round_trip_preserves_interface_state(self):
        backend = FakeBackend()
        initial = {
            name: {
                "mac": item["mac"],
                "mtu": item["mtu"],
                "up": item["up"],
                "addresses": list(backend.addresses[name]),
            }
            for name, item in backend.interfaces.items()
        }
        self.attach_backend(backend)
        req = request(self.tmp_path)

        prepared = bonding.prepare(req)
        self.assertEqual(prepared["status"], "READY", prepared)
        self.assertEqual(backend.interfaces["nst_bond0"]["alias"], "codex:bond-test-01:nst_bond0")
        self.assertEqual(backend.interfaces["port0"]["master"], "nst_bond0")
        self.assertEqual(bonding.verify(req)["status"], "READY")

        restored = bonding.restore(req)
        self.assertEqual(restored["status"], "RESTORED")
        for name, expected in initial.items():
            self.assertEqual(backend.interfaces[name]["mac"], expected["mac"])
            self.assertEqual(backend.interfaces[name]["mtu"], expected["mtu"])
            self.assertEqual(backend.interfaces[name]["up"], expected["up"])
            self.assertIsNone(backend.interfaces[name]["master"])
            self.assertEqual(backend.addresses[name], expected["addresses"])
        self.assertNotIn("nst_bond0", backend.interfaces)

    def test_preflight_blocks_management_interface_without_mutation(self):
        backend = FakeBackend()
        self.attach_backend(backend)
        req = request(self.tmp_path, management_interfaces=["port0"])

        result = bonding.prepare(req)

        self.assertEqual(result["status"], "BLOCKED", result)
        self.assertTrue(any("management interface" in error for error in result["errors"]))
        self.assertFalse(any(command[:3] == ["ip", "link", "add"] for command in backend.commands))
        self.assertFalse((self.tmp_path / "bonding_state.json").exists())

    def test_preflight_blocks_default_route_without_mutation(self):
        backend = FakeBackend()
        backend.routes = [{"dst": "default", "dev": "port1"}]
        self.attach_backend(backend)
        req = request(self.tmp_path)

        result = bonding.prepare(req)

        self.assertEqual(result["status"], "BLOCKED")
        self.assertTrue(any("default-route interface" in error for error in result["errors"]))
        self.assertFalse(any(command[:3] == ["ip", "link", "add"] for command in backend.commands))
        self.assertFalse((self.tmp_path / "bonding_state.json").exists())

    def test_same_pci_function_card_is_rejected_as_not_cross_card(self):
        backend = FakeBackend()
        backend.interfaces["port1"]["bdf"] = "0000:3b:00.1"
        backend.interfaces["port1"]["card_key"] = "0000:3b:00"
        self.attach_backend(backend)

        result = bonding.prepare(request(self.tmp_path))

        self.assertEqual(result["status"], "BLOCKED")
        self.assertTrue(any("same card" in error for error in result["errors"]))
        self.assertFalse(any(command[:3] == ["ip", "link", "add"] for command in backend.commands))

    def test_mode2_applies_explicit_hash_policy(self):
        backend = FakeBackend()
        self.attach_backend(backend)
        bond = {
            "name": "nst_bond0",
            "slaves": ["port0", "port1"],
            "address": "192.0.2.1/24",
        }
        req = request(self.tmp_path, mode=2, bonds=[bond], xmit_hash_policy="layer3+4")

        result = bonding.prepare(req)

        self.assertEqual(result["status"], "READY", result)
        self.assertIn(
            ["ip", "link", "set", "dev", "nst_bond0", "type", "bond", "xmit_hash_policy", "layer3+4"],
            backend.commands,
        )

    def test_partial_setup_retains_writeahead_and_restore_recovers(self):
        backend = FakeBackend()
        backend.fail_master_once = "port1"
        self.attach_backend(backend)
        req = request(self.tmp_path)

        result = bonding.prepare(req)
        state_path = self.tmp_path / "bonding_state.json"
        state = json.loads(state_path.read_text(encoding="utf-8"))
        self.assertEqual(result["status"], "BLOCKED")
        self.assertEqual(state["status"], "PARTIAL")
        self.assertEqual(state["interfaces"]["port0"]["mac"], "02:00:00:00:00:10")
        self.assertTrue(state["mutation_plan"])
        self.assertEqual(backend.interfaces["port0"]["master"], "nst_bond0")

        restored = bonding.restore(req)
        self.assertEqual(restored["status"], "RESTORED")
        self.assertNotIn("nst_bond0", backend.interfaces)
        self.assertIsNone(backend.interfaces["port0"]["master"])
        self.assertIsNone(backend.interfaces["port1"]["master"])

    def test_restore_refuses_bond_with_changed_ownership_alias(self):
        backend = FakeBackend()
        self.attach_backend(backend)
        req = request(self.tmp_path)
        prepared = bonding.prepare(req)
        self.assertEqual(prepared["status"], "READY", prepared)
        backend.interfaces["nst_bond0"]["alias"] = "someone-elses-link"
        mutating_before = len([c for c in backend.commands if c[:3] == ["ip", "link", "set"]])

        result = bonding.restore(req)

        mutating_after = len([c for c in backend.commands if c[:3] == ["ip", "link", "set"]])
        self.assertEqual(result["status"], "BLOCKED")
        self.assertIn("nst_bond0", backend.interfaces)
        self.assertEqual(mutating_after, mutating_before)


if __name__ == "__main__":
    unittest.main()

