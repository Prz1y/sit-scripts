# Supervised ECC payload

This copy is used by the supervised pressure runner and carries its original guide. Supply the matching `memscan/memtester` executable and compiled `kkmmap.ko` module for the target's approved run.

## Repository notes

- Executable helper modules (`libcommon/parser.py`, `memscan/access_memory.py`, `memscan/mem_region.py`, `memscan/memtester_malloc.py`) use `#!/usr/bin/env python3` shebangs.
- In `libcommon/parser.py`, `--always` defaults to `True` (with `type=bool`, so `--always False` evaluates to `True`), differing from the vendor readme claim of `False`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run.py](run.py) | Runs the vendor ECC pressure and memscan workflow. | Called by the supervised memory suite. Keep its package-relative `eccmem.conf` and source/dependency layout. |
| [Makefile](Makefile) | Builds/installs `kkmmap.ko` and Python dependencies. | Requires matching kernel headers (`kernel-devel` or `linux-headers-$(uname -r)`). |
| [eccmem.conf](eccmem.conf) | Configures `threshold=2` and `scan_time=1`. | Read by `libcommon/config.py`. |
| [requirements.txt](requirements.txt) | Pinned Python dependencies (`oslo.concurrency==4.5.1`, `psutil==7.0.0`). | Install into `.venv` alongside `PyYAML` as shown in the parent guide. |

## Subdirectories

- [ECC kernel mapping sources](kkmmap/README.md)
- [ECC support library](libcommon/README.md)
- [ECC scanning modules](memscan/README.md)

## References

- [Original package README](readme.md)
