# Intel MLC and STREAM

The V15 wrappers run a memory performance matrix using the external Intel MLC executable and companion STREAM sources. The latency runner provides short and formal profiles.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Mem_perf_test_V15.sh](Mem_perf_test_V15.sh) | Runs the V15 memory bandwidth/latency matrix and records machine information. | Put the Intel MLC executable at the expected `./mlc` path, meet the STREAM prerequisites and run `sudo bash Mem_perf_test_V15.sh` from this directory. |
| [Mem_perf_test_V15_locale_fix.sh](Mem_perf_test_V15_locale_fix.sh) | V15 variant for the locale-sensitive parsing path. | Use the same working directory and tools as V15, then `sudo bash Mem_perf_test_V15_locale_fix.sh` when this variant is required. |
| [run_lat_mlc_tests.sh](run_lat_mlc_tests.sh) | Runs configurable MLC latency and load sweeps. | Use `bash run_lat_mlc_tests.sh --help` for labels and target settings. The default is quick and `--full` selects the longer profile. |

## Subdirectories

- [Upstream STREAM source](STREAM-master/README.md)

## References

- [Original package reference](readme.txt)
