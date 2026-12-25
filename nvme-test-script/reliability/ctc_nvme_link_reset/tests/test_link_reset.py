"""Offline checks for identity preservation and acceptance of actual fio results."""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

MODULE = Path(__file__).resolve().parents[1] / "nvme_link_reset_test.py"
SPEC = importlib.util.spec_from_file_location("link_reset", MODULE)
lr = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = lr
SPEC.loader.exec_module(lr)


def target(device="/dev/nvme0n1", speed="32.0 GT/s PCIe"):
    return lr.Target("SERIAL1", device, "nvme0", "CTC TEST", "0000:6d:00.0",
                     "/sys/bus/pci/slots/29/power", 128 * 1024 * 1024,
                     speed, 4)


def fio_result(phase="mixed", error=0):
    # Independent fixture: these values come from the R123 specification.
    options = {"direct": "1", "ioengine": "libaio", "bs": "128k",
               "iodepth": "128", "numjobs": "1", "verify": "pattern",
               "verify_pattern": "0x5aa5c33c%o",
               "rw": {"mixed": "randrw", "verify": "randread"}.get(phase, "write")}
    if phase == "mixed":
        options["rwmixread"] = "70"
        options["do_verify"] = "1"
        options["verify_backlog"] = "4096"
    return {"jobs": [{"error": error, "job options": options,
                      "read": {"io_bytes": 4096},
                      "write": {"io_bytes": target().size}}]}


class LinkResetTests(unittest.TestCase):
    def test_default_is_read_only_and_500_rounds(self):
        args = lr.parse_args(["--serials", "SERIAL1", "--expect-host-serial", "HOST",
                              "--expect-model", "CTC TEST", "--output", "unused"])
        self.assertFalse(args.execute)
        self.assertEqual(args.rounds, 500)

    def test_smoke_is_distinct_and_bounded(self):
        args = lr.parse_args(["--serials", "SERIAL1", "--expect-host-serial", "HOST",
                              "--expect-model", "CTC TEST", "--output", "unused", "--smoke"])
        self.assertEqual(args.rounds, 1)
        self.assertIn("--size=67108864", lr.fio_options(target(), "fill1", 1, True))

    def test_mixed_power_error_is_only_accepted_in_cut_window(self):
        for error in (5, 6, 19, 28):
            result = fio_result(error=error)
            with self.assertRaises(lr.TestError):
                lr.validate_fio(result, "mixed")
            self.assertEqual(lr.validate_fio(result, "mixed", cut_window=True)["error"], error)

    def test_power_ack_callback_runs_once_before_helper_exits(self):
        with tempfile.TemporaryDirectory() as folder:
            args = lr.parse_args(["--serials", "SERIAL1", "--expect-host-serial", "HOST",
                                  "--expect-model", "CTC TEST", "--output", folder])
            runner = lr.Runner(args)
            ack = Path(folder) / "ack.result"
            callback = mock.Mock()
            program = "import pathlib,time; pathlib.Path(%r).write_text('WriteExit=0'); time.sleep(0.2)" % str(ack)
            rc, _, _ = runner.command([sys.executable, "-c", program], "ack_test",
                                       ack_path=ack, on_ack=callback)
            self.assertEqual(rc, 0)
            callback.assert_called_once_with()

    def test_verification_error_is_never_waived(self):
        for cut in (False, True):
            with self.assertRaises(lr.TestError):
                lr.validate_fio(fio_result(error=84), "mixed", cut_window=cut)

    def test_fio_329_signal_exit_requires_owned_cut_window_and_clean_job(self):
        lr.validate_fio_exit(128, 0, cut_window=True, owned_interrupt=True)
        for kwargs in ({'cut_window': False, 'owned_interrupt': True},
                       {'cut_window': True, 'owned_interrupt': False}):
            with self.assertRaises(lr.TestError):
                lr.validate_fio_exit(128, 0, **kwargs)
        with self.assertRaises(lr.TestError):
            lr.validate_fio_exit(128, 84, cut_window=True, owned_interrupt=True)
        with self.assertRaises(lr.TestError):
            lr.validate_fio_exit(9, 0, cut_window=True, owned_interrupt=True)

    def test_no_io_and_wrong_fio_parameters_are_rejected(self):
        for modify in (lambda job: job["read"].update(io_bytes=0),
                       lambda job: job["job options"].update(iodepth="32"),
                       lambda job: job["job options"].update(rw="rw"),
                       lambda job: job["job options"].update(verify="0"),
                       lambda job: job["job options"].update(do_verify="0")):
            result = fio_result()
            modify(result["jobs"][0])
            with self.assertRaises(lr.TestError):
                lr.validate_fio(result, "mixed", cut_window=True)

    def test_full_fill_requires_actual_written_bytes(self):
        result = fio_result("fill1")
        result["jobs"][0]["write"]["io_bytes"] -= 1
        with self.assertRaises(lr.TestError):
            lr.validate_fio(result, "fill1", expected_size=target().size)

    def test_full_fill_includes_non_128k_tail_without_overlapping(self):
        disk = lr.dataclasses.replace(target(), size=target().size + 512 * 17)
        main = dict(arg[2:].split("=", 1) for arg in lr.fio_options(disk, "fill1", 1) if "=" in arg)
        tail = dict(arg[2:].split("=", 1) for arg in lr.fio_options(disk, "fill1_tail", 1) if "=" in arg)
        self.assertEqual(int(main["size"]) + int(tail["size"]), disk.size)
        self.assertEqual(int(tail["offset"]), int(main["size"]))
        self.assertEqual(tail["bs"], "512")
        self.assertEqual(main["bs"], "128k")
        check = lr.fio_options(disk, "verify_tail", 1)
        self.assertIn("--offset=" + main["size"], check)
        self.assertIn("--rw=read", check)

    def test_returning_name_changes_without_losing_baseline_link(self):
        runner = object.__new__(lr.Runner)
        original = target()
        with mock.patch.object(runner, "inventory", return_value=[
                target("/dev/nvme7n2", "16.0 GT/s PCIe")]):
            found = runner.resolve(original)
        self.assertEqual(found.device, "/dev/nvme7n2")
        self.assertEqual(found.speed, original.speed)

    def test_serial_reuse_at_different_bdf_is_rejected(self):
        runner = object.__new__(lr.Runner)
        changed = lr.dataclasses.replace(target(), bdf="0000:aa:00.0")
        with mock.patch.object(runner, "inventory", return_value=[changed]):
            with self.assertRaises(lr.TestError):
                runner.resolve(target())

    def test_incomplete_or_contaminated_json_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "fio.json"
            for contents in ('{"jobs":', '{"jobs": []} trailing'):
                path.write_text(contents)
                with self.assertRaises((ValueError, lr.TestError)):
                    lr.read_json_output(path)

    def test_power_timeout_does_not_abandon_other_powered_off_disks(self):
        runner = object.__new__(lr.Runner)
        other = lr.dataclasses.replace(target(), serial="SERIAL2")
        runner.processes = {}
        runner.off_targets = {"SERIAL1": target(), "SERIAL2": other}
        runner.power_timeouts = {"SERIAL1"}
        runner.attempt = Path("unused")
        with mock.patch.object(runner, "power") as power:
            runner.cleanup()
        self.assertEqual(power.call_count, 1)
        self.assertEqual(power.call_args.args[0].serial, "SERIAL2")

    def test_readonly_mode_never_dispatches_io_or_power(self):
        with tempfile.TemporaryDirectory() as folder:
            args = lr.parse_args(["--serials", "SERIAL1", "--expect-host-serial", "HOST",
                                  "--expect-model", "CTC TEST", "--output", folder])
            runner = lr.Runner(args)
            with mock.patch.object(runner, "prepare", return_value=["Mounted target: nvme0n1"]), \
                    mock.patch.object(runner, "start_fio") as fio, \
                    mock.patch.object(runner, "power") as power, \
                    mock.patch.object(runner, "metadata") as metadata, \
                    mock.patch.object(runner, "event"):
                self.assertEqual(runner.run(), 0)
            fio.assert_not_called()
            power.assert_not_called()
            metadata.assert_not_called()

    def test_network_workloads_are_recorded_without_blocking_by_default(self):
        runner = object.__new__(lr.Runner)
        with mock.patch.object(runner, "command", return_value=(
                0, "100 iperf2\n101 iperf3\n102 sshd\n", "")), \
                mock.patch.object(lr.Path, "read_text", return_value=""):
            blockers = runner.occupancy([])
        self.assertEqual(blockers, [])
        self.assertEqual(runner.network_workloads, ["100 iperf2", "101 iperf3"])

    def test_recording_iperf_does_not_waive_active_storage_work(self):
        runner = object.__new__(lr.Runner)
        with mock.patch.object(runner, "command", return_value=(
                0, "100 iperf2\n200 fio\n", "")), \
                mock.patch.object(lr.Path, "read_text", return_value=""):
            blockers = runner.occupancy([])
        self.assertEqual(blockers, ["Active workload: 200 fio"])
        self.assertEqual(runner.network_workloads, ["100 iperf2"])

    def test_mismatched_host_stops_before_device_inventory(self):
        with tempfile.TemporaryDirectory() as folder:
            args = lr.parse_args(["--serials", "SERIAL1", "--expect-host-serial", "HOST",
                                  "--expect-model", "CTC TEST", "--output", folder])
            runner = lr.Runner(args)
            with mock.patch.object(lr.os, "name", "posix"), \
                    mock.patch.object(lr.os, "geteuid", return_value=0, create=True), \
                    mock.patch.object(runner, "command", return_value=(0, "OTHER_HOST\n", "")), \
                    mock.patch.object(runner, "inventory") as inventory:
                with self.assertRaises(lr.SetupError):
                    runner.prepare()
            inventory.assert_not_called()

    def test_resume_counts_only_committed_rounds(self):
        with tempfile.TemporaryDirectory() as folder:
            args = lr.parse_args(["--serials", "SERIAL1", "--expect-host-serial", "HOST",
                                  "--expect-model", "CTC TEST", "--output", folder])
            runner = lr.Runner(args)
            runner.metadata()
            records = [{"event": "ROUND_COMMITTED", "round": 17},
                       {"event": "ROUND_STARTED", "round": 18},
                       {"event": "INTERRUPTED", "completed_rounds": 17}]
            (Path(folder) / "events.jsonl").write_text(
                "".join(json.dumps(row) + "\n" for row in records))
            args.resume = True
            runner.metadata()
            self.assertEqual(runner.completed, 17)
            args.rounds = 100
            with self.assertRaises(lr.SetupError):
                runner.metadata()

    def test_cleanup_signals_only_the_owned_fio_group(self):
        runner = object.__new__(lr.Runner)
        process = mock.Mock(pid=12345)
        process.poll.return_value = None
        runner.processes = {"SERIAL1": (process, None, None, None)}
        runner.off_targets = {}
        runner.power_timeouts = set()
        with mock.patch.object(lr.os, "killpg", create=True) as killpg:
            runner.cleanup()
        killpg.assert_called_once_with(12345, lr.signal.SIGINT)


if __name__ == "__main__":
    unittest.main()
