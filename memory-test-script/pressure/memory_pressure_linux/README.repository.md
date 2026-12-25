# Supervised Linux memory pressure

The original package guide explains smoke/formal/high-frequency cases and evidence. The repository holds a source subset of the distributed package. `launch.sh` verifies `SHA256SUMS` before starting.

## How to use

In this checkout, `SHA256SUMS` has **5** matching files, **2** missing entries (`reference/Memtester_Stress_Test_Linux_HE.sh` and `tools/eccmem/memscan/memtester`), and **24** mismatches (**19** CRLF-only line-ending diffs in Windows checkout and **5** content diffs: `tools/eccmem/readme.md` plus the 4 `tools/eccmem/` Python modules updated to `#!/usr/bin/env python3`). Use the matching complete distribution for a standard `SHA256SUMS`-checked launch or deployment. The original README remains the run procedure for that distribution.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [launch.sh](launch.sh) | Verifies `SHA256SUMS`, then starts supervised `memtester`, `eccmem`, or `stressapptest` in a dedicated `tmux` session. | `bash launch.sh <memtester\|eccmem\|stressapptest> <smoke\|formal\|highfreq> [--bios-configured] [--memtester-cpu-basis=logical\|physical]`. `highfreq` applies only to `stressapptest`; `--memtester-cpu-basis` applies only to `memtester`. Uses `.venv/bin/python3` when present (or `PYTHON_BIN`). |
| [memory_suite.py](memory_suite.py) | Verifies case setup, supervises the workload and writes results. | Use through `launch.sh` and the documented status/stop methods in the original guide. |
| [build_stressapptest.sh](build_stressapptest.sh) | Verifies provenance SHA-256 and builds pinned `stressapptest` 1.0.11 under `build/` without system install. | Requires `python3`, `gcc`, `g++`, `make`, `tar`, `sha256sum`, `flock`, and valid `target.json`. Optional `BUILD_JOBS` (default `4`) and `PYTHON_BIN`. Logs to `build_logs/`. |
| [eccmem_memtester_adapter.py](eccmem_memtester_adapter.py) | Adapts eccmem sub-page allocation remainders for its `memtester` child. | Called by the supervised ECC workflow where configured. |
| [target.example.json](target.example.json) | Template for host identity (`expected_serial`, `expected_memory_part`, `expected_dimm_count`). | Copy to `target.json` on the assigned SUT and replace placeholder values. |
| [SHA256SUMS](SHA256SUMS) | Distribution checksum manifest checked by `launch.sh`. | Verified against the complete Linux release tarball before formal runs. |
| [vendor_integrity.json](vendor_integrity.json) | Vendor payload integrity metadata checked by `memory_suite.py`. | Do not alter in deployed release copies. |

## Subdirectories

- [Sequenced pressure helper](extras/README.md)
- [Supervised pressure tool sources](tools/README.md)

## References

- [Original package README](README.md)
