"""Unit tests for CPU-list parsing and SMT-aware affinity validation."""

import os
import sys
import tempfile
import unittest


LIB_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "lib"))
if LIB_DIR not in sys.path:
    sys.path.insert(0, LIB_DIR)

import affinity


class CpuListTests(unittest.TestCase):
    def test_parse_linux_cpu_list(self):
        self.assertEqual(
            affinity.parse_cpu_set("0-3,8,10-11"),
            {0, 1, 2, 3, 8, 10, 11},
        )

    def test_format_cpu_list_compacts_adjacent_ids(self):
        self.assertEqual(affinity.format_cpu_list({11, 3, 2, 1, 8}), "1-3,8,11")

    def test_parse_rejects_reversed_range(self):
        with self.assertRaises(ValueError):
            affinity.parse_cpu_set("4-2")

    def test_parse_rejects_invalid_syntax(self):
        with self.assertRaises(ValueError):
            affinity.parse_cpu_set("0-1,,3")


class SiblingValidationTests(unittest.TestCase):
    def test_app_and_irq_sibling_conflict_is_detected(self):
        siblings = {
            0: {0, 4},
            1: {1, 5},
            2: {2, 6},
            3: {3, 7},
            4: {0, 4},
            5: {1, 5},
            6: {2, 6},
            7: {3, 7},
        }
        bindings = {
            "ens1f0": {
                "app_set": {0, 1},
                "irq_set": {4, 5},
            }
        }

        errors = affinity._validate_sets(
            bindings=bindings,
            online=set(range(8)),
            allowed=set(range(8)),
            sibling_map=siblings,
            protected=set(),
        )

        self.assertTrue(any("same SMT core" in error for error in errors))

    def test_disjoint_physical_cores_pass(self):
        siblings = {cpu: {cpu, cpu + 4} for cpu in range(4)}
        siblings.update({cpu + 4: {cpu, cpu + 4} for cpu in range(4)})
        bindings = {
            "ens1f0": {
                "app_set": {0, 1},
                "irq_set": {2, 3},
            }
        }

        errors = affinity._validate_sets(
            bindings=bindings,
            online=set(range(8)),
            allowed=set(range(8)),
            sibling_map=siblings,
            protected=set(),
        )

        self.assertEqual(errors, [])


class RestoreTests(unittest.TestCase):
    def test_restore_without_irq_state_is_idempotent_noop(self):
        with tempfile.TemporaryDirectory() as run_dir:
            result = affinity.restore({"run_dir": run_dir, "token": "smoke"})

        self.assertEqual(result["status"], "RESTORED")
        self.assertFalse(result["changed"])
        self.assertEqual(result["restored"], [])


if __name__ == "__main__":
    unittest.main()
