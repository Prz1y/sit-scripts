# Tianyi Cloud DDR5 qualification

Run inventory/recognition first, then the case-specific pressure or performance path. Prepare STREAM, the required lmbench tools and the Intel MLC executable before performance. Use the Redfish inventory helper from a machine with BMC access.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [memory_system_identify_test.sh](memory_system_identify_test.sh) | Runs the DIMM/system recognition case. | Run on the assigned SUT using the script's expected DIMM settings and save its identification evidence. |
| [get_sys_info.sh](get_sys_info.sh) | Collects host and DIMM information for the suite. | Run on the SUT and keep its inventory with the case evidence. |
| [redfish_memory_info.py](redfish_memory_info.py) | Reads BMC-side memory inventory using Redfish. | `python3 redfish_memory_info.py --help` lists `--host`, user/authentication, timeout and output options. Use the assigned BMC. |
| [setup_perf_env.sh](setup_perf_env.sh) | Prepares STREAM, lmbench and Intel MLC for performance cases. | Review download and build paths, then run it on the SUT when setting up the approved tools. |
| [build_lmbench.sh](build_lmbench.sh) | Builds the required lmbench executables. | Use on the SUT with the source/build paths and toolchain expected in the script. |
| [check_and_build.sh](check_and_build.sh) | Checks and prepares the performance-tool binaries. | Run before the performance case on an assigned test host with the matching sources. |
| [persist_tools.sh](persist_tools.sh) | Makes prepared tools available from the intended test paths. | Review its source and destination settings before running on the SUT. |
| [memory_perf_test.sh](memory_perf_test.sh) | Runs the STREAM/MLC/lmbench performance matrix. | `bash memory_perf_test.sh --dryrun` displays the configured plan. Use `--run` after the case dependencies and placement are set. |
| [mem_stress_test.sh](mem_stress_test.sh) | Runs the 48-hour memory stress case and monitor. | Use `bash mem_stress_test.sh dryrun` to inspect the configured workload and monitoring. Use `start`, `status` or `stop` for the matching 48-hour case. |
| [memory_pressure_test.sh](memory_pressure_test.sh) | Starts, checks and stops the configured memory pressure process. | Use `bash memory_pressure_test.sh start`, `status` or `stop` and preserve the run log. |

## Subdirectories

- [DDR5 STREAM build input](perf_tools/README.md)
