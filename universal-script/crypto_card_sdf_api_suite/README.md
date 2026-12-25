# CSM-01 SDF API validation

A vendor-library validation harness and the captured compile/run wrapper. The wrapper names a case-specific source and PIN file under /tmp. Prepare the assigned card, SDK, and case PIN privately before compiling.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_api_suite.sh](run_api_suite.sh) | Compiles the SDF test and runs it with the expected local files. | Review `SRC`, `BIN` and `PIN` and stage the matching source and PIN paths before `bash run_api_suite.sh`. The compile requires `gcc`, `/usr/local/include/qcsm-sdf` and `libcsmsdf_shared`. |
| [csm_sdf_api_suite_auditfix.c](csm_sdf_api_suite_auditfix.c) | Exercises CSM-01 SDF APIs and records individual test outcomes. | Build with the GCC invocation in the wrapper, preserving the SDK headers, library, device and PIN prerequisites. This is C source. |
