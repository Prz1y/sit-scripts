# Hygon PC-PERF-Stream support sources

Package support for the V1.10 launcher. Keep the SITLib files together and use the matching Open64/STREAM artifacts for the selected platform.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [__init__.py](__init__.py) | Defines the helper package. | Imported by the parent run.py. |
| [utils.py](utils.py) | Supplies execution and STREAM result handling helpers. | Imported by the parent run.py. |
| [stream.c](stream.c) | STREAM benchmark source consumed by the performance setup. | Build using the matching toolchain and case definitions in the parent guide. |
