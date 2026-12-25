# ECC testing and memory mapping

This directory contains the Sangfor suite, the 12-hour case wrapper and a direct memscan check. The ECC code uses matching Linux kernel headers, the `kkmmap` module and a `memtester` executable.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [eccmem(Sangfor)_12h_test.sh](eccmem%28Sangfor%29_12h_test.sh) | Supervises the case-specific ECC pressure loop and saves pre/post system logs. | Defaults: `TOOL_DIR=/root/Sangfor_loading_0830/common-all-all-server-hw-eccmem`, `RESULT_ROOT=/root/eccmem_test`, `MINUTES=720`, `P_NUM=32`, `CHECK_INTERVAL=600`. Always override `IPMITOOL` (the script ships with a hardcoded default target and credentials) and run `IPMITOOL="ipmitool -I lanplus -H <bmc-ip> -U <user> -P <pass>" sudo bash 'eccmem(Sangfor)_12h_test.sh'`. |
| [test_memscan.py](test_memscan.py) | Directly invokes `mem_region.get_memory_region()` and `access_memory.mem_scan()` with `p_num=4` against the adjacent eccmem copy. | Requires root, loaded `/dev/kkmmap`, and Python dependencies; NOT safe for offline CI discovery. Run `sudo python3 test_memscan.py` only on the assigned test host. |

## Notes

- `eccmem(Sangfor)_12h_test.sh` checks `${TOOL_DIR}/run.py`, loads `${TOOL_DIR}/modules/kkmmap.ko` if not already loaded, verifies `/dev/kkmmap`, checks `psutil`/`oslo_concurrency`, records a `/var/log/messages` line baseline (does not fall back to `/var/log/syslog`), captures `journalctl --since/--until` to `logs_after/journal_after.txt`, clears `dmesg` after saving `logs_before/dmesg_before.txt`, and diffs BMC SEL without clearing it. At the end it runs `killall -9 python3` and `pkill -9 -x memtester`.
- If `/var/log/messages` is absent, `logs_after/messages_after.txt` is not written and `MSG_HITS` defaults to `0`; review `logs_after/journal_after.txt` manually.
- Python helper modules under `common-all-all-server-hw-eccmem/` (`libcommon/parser.py`, `memscan/access_memory.py`, `memscan/mem_region.py`, `memscan/memtester_malloc.py`) use `#!/usr/bin/env python3` shebangs.
- In `libcommon/parser.py`, `--always` actually defaults to `True` (with `type=bool`, so `--always False` evaluates to `True`), differing from the vendor readme claim of `False`. Use `--runtime=<seconds>` or process termination when bounded execution is needed.

## Subdirectories

- [Sangfor ECC suite source](common-all-all-server-hw-eccmem/readme.md)

## References

- [Evidence and explanation of the read-scan and memmap paths](eccmem_memmap_notes.md)
