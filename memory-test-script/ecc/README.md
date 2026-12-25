# ECC testing and memory mapping

This directory contains the Sangfor suite, the 12-hour case wrapper and a direct memscan check. The ECC code uses matching Linux kernel headers, the kkmmap module and a memtester executable.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [eccmem(Sangfor)_12h_test.sh](eccmem%28Sangfor%29_12h_test.sh) | Supervises the case-specific ECC pressure loop and saves pre/post system logs. | Read TOOL_DIR and the environment controls in the memory usage guide. Point the test copy at the installed suite. Run `sudo bash 'eccmem(Sangfor)_12h_test.sh'` after confirming the authorized log handling and target occupancy. |
| [test_memscan.py](test_memscan.py) | Checks the direct memory-scan path using the adjacent eccmem copy. | Keep this file beside the suite. After installing the version-matched kernel module and Python dependencies, run `sudo python3 test_memscan.py` for the intended check. |

## Subdirectories

- [Sangfor ECC suite source](common-all-all-server-hw-eccmem/readme.md)

## References

- [Evidence and explanation of the read-scan and memmap paths](eccmem_memmap_notes.md)
