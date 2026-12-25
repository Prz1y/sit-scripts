# Hygon STREAM launchers

Use the STREAM variant that matches the measurement's core and socket placement. Keep the `gcc/` and `opencc/` directories and supply the corresponding compiled STREAM executables for `opencc` mode (`gcc` mode compiles `gcc/stream.c` at runtime). Launchers require a Hygon CPU (`Vendor ID: HygonGenuine`, exiting `0` otherwise), `numactl`, `lscpu`, and root write access to `/sys/kernel/mm/transparent_hugepage/{enabled,defrag}`.

## Options summary (`getopts`)

`run.sh`, `run2.sh`, `hygon_run_symmetric_cores.sh`, and `run_socket_control.sh` use `getopts` with `-h` for usage (not `--help`):

- `-h`: print usage and exit `0`
- `-c <opencc|gcc>`: compiler type (default: `opencc`)
- `-t <multi|single>`: run mode (default: `multi`)
- `-a <integer>`: manual `STREAM_ARRAY_SIZE` override (default: table-tuned `opt_array_size`, else L3-cache-based estimate)
- `-n <count>`: core/thread limit (`run2.sh`: any positive count `<= max_cores`, NUMA-interleaved if >1 memory node else sequential; `hygon_run_symmetric_cores.sh` and `run_socket_control.sh`: `2|4|8|16|32|64`, multi mode on 2 sockets only)
- `-s <0|1>`: socket restriction (`run_socket_control.sh` only; requires `-n`, where `-n` is the core count on the selected socket)

> Note: The launchers set THP to `always` for `gcc` multi mode and `never` otherwise, and run `chmod +x opencc/* gcc/*` before executing. In the `gcc` multi branch the printed `GO64_OMP_AFFINITY_MAP` line is display-only; `GOMP_CPU_AFFINITY` is what is actually exported.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run.sh](run.sh) | Runs the selected compiler and STREAM mode using platform topology. | From this directory run `bash run.sh -h`, then pass `-c`, `-t`, and optional `-a`. |
| [run2.sh](run2.sh) | Variant with an explicit single-run thread count (`-n <threads>`). | From this directory review `bash run2.sh -h` and pass `-n <threads>` (multi mode). |
| [run_tests.sh](run_tests.sh) | Sweeps `run.sh` across `CORES=(2 4 8 16 32 64)`, scaling `STREAM_ARRAY_SIZE` by L3 topology (fallback: thread ratio) and falling back to `gcc` if `opencc` is unavailable. | From this directory run `bash run_tests.sh [-c opencc|gcc] [-t multi|single]`. Writes `stream_results_<compiler>_<run_type>_<ts>/stream_summary_*.csv`, `raw/stream_<c>_cores.log`, and `numactl -H`. |
| [hygon_run_symmetric_cores.sh](hygon_run_symmetric_cores.sh) | Selects equal physical cores across both sockets in a 2-socket system. | Review `bash hygon_run_symmetric_cores.sh -h`, then pass `-n <2|4|8|16|32|64>`. |
| [run_socket_control.sh](run_socket_control.sh) | Restricts multi-mode core selection to one socket (`-s <0|1>` with `-n`). | Review `bash run_socket_control.sh -h` and pass `-s <0|1> -n <2|4|8|16|32|64>`. |
| [stream_latency.sh](stream_latency.sh) | Pure POSIX `/bin/sh` helper for the STREAM-related latency workflow. | Sets THP `never`, `OMP_NUM_THREADS=16`, `O64_OMP_AFFINITY_MAP="0 4 8 12 16 20 24 28 32 36 40 44 48 52 56 60"`, and runs `./stream.openmp` from the working directory. |

## Subdirectories

- [STREAM GCC source](gcc/README.md)
- [STREAM OpenCC source](opencc/README.md)

## References

- [Original upstream note](readme.txt)
