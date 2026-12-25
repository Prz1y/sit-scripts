# Supervised Linux memory pressure

The original package guide explains smoke/formal/high-frequency cases and evidence. The repository holds a source subset of the distributed package. The launcher checks SHA256SUMS before starting.

## How to use

In this checkout the manifest is missing the case reference script and the bundled eccmem memtester executable, and two included files differ from the distribution hashes. Use the matching complete distribution for a standard launch or deployment. The original README remains the run procedure for that distribution.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [launch.sh](launch.sh) | Starts supervised memtester, ECC or stressapptest. | With the complete package and assigned target configuration use `bash launch.sh <memtester-or-eccmem-or-stressapptest> <smoke-or-formal-or-highfreq>`. Use the original guide for optional case flags. |
| [memory_suite.py](memory_suite.py) | Verifies case setup, supervises the workload and writes results. | Use through launch.sh and the documented status/stop methods in the original guide. |
| [build_stressapptest.sh](build_stressapptest.sh) | Builds pinned stressapptest within the assigned project directory. | Follow the original build workflow with the compiler dependencies and a verified source archive. |
| [eccmem_memtester_adapter.py](eccmem_memtester_adapter.py) | Adapts eccmem sub-page allocation remainders for its memtester child. | Called by the supervised ECC workflow where configured. |

## Subdirectories

- [Sequenced pressure helper](extras/README.md)
- [Supervised pressure tool sources](tools/README.md)

## References

- [Original package README](README.md)
