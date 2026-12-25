# CSM-01 SDF API validation

A vendor-library validation harness and its captured compile/run wrapper. Prepare the assigned card, SDK headers/libraries, and case PIN privately before compiling.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_api_suite.sh](run_api_suite.sh) | Compiles and runs the SDF test against fixed `/tmp` staging paths (`SRC=/tmp/csm_sdf_api_suite_20261028_092744.c`, `BIN=/tmp/csm_sdf_api_suite_20261028_092744`, `PIN=/tmp/csm_usk1_pin_20261028_092744.bin`). | Stage the matching source and PIN files before `bash run_api_suite.sh`. Requires `gcc`, `/usr/local/include/qcsm-sdf`, and `/usr/local/lib/libcsmsdf_shared`. Note: its `EXIT` trap removes `$BIN`, `$SRC`, `$PIN`, and its hardcoded `$RUNNER` path after execution. |
| [csm_sdf_api_suite_auditfix.c](csm_sdf_api_suite_auditfix.c) | Exercises CSM-01 SDF APIs and records individual test outcomes. | Vendor-header-dependent C source (`-std=c11 -I/usr/local/include/qcsm-sdf -L/usr/local/lib -lcsmsdf_shared -Wl,-rpath,/usr/local/lib`). |
