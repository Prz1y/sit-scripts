# Hygon STREAM launchers

Use the STREAM variant that matches the measurement's core and socket placement. Keep the GCC/OpenCC directories and supply the corresponding compiled STREAM executables. The launchers select binaries by CPU, threads and working set, so retain the expected names from the original kit.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run.sh](run.sh) | Runs the selected compiler and STREAM mode using platform topology. | From this directory start with `bash run.sh --help` and select compiler, single or multi mode, and core settings. |
| [run2.sh](run2.sh) | Variant with an explicit single-run core count. | Review `bash run2.sh --help` and use `-n <cores>` as shown in the script. |
| [run_tests.sh](run_tests.sh) | Runs the original launcher across a multi-core sweep and aggregates output. | From this directory use `bash run_tests.sh` with the underlying launcher options appropriate to the test. |
| [hygon_run_symmetric_cores.sh](hygon_run_symmetric_cores.sh) | Selects symmetric core placement for STREAM. | Review `bash hygon_run_symmetric_cores.sh --help`, then select the core setup matching the case. |
| [run_socket_control.sh](run_socket_control.sh) | Variant with a socket selection and explicit placement controls. | Review `bash run_socket_control.sh --help` and use only the assigned socket/core range. |
| [stream_latency.sh](stream_latency.sh) | Helper for the STREAM-related latency workflow. | Read the script's platform/tool settings and prepare the matching latency binary, then run from the suite directory. |

## Subdirectories

- [STREAM GCC source](gcc/README.md)
- [STREAM OpenCC source](opencc/README.md)

## References

- [Original upstream note](readme.txt)
