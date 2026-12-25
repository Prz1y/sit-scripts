# Upstream STREAM source

The C and Fortran sources, Makefile and timing shim are used to build the STREAM memory bandwidth benchmark. Preserve the upstream license with the sources.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Makefile](Makefile) | Upstream STREAM build targets. | Build with `make` after adjusting compiler/flags as documented upstream. |
| [stream.c](stream.c) | Main C benchmark. | Build and run using the compiler, working-set and OpenMP guidance in the upstream README. |
| [stream.f](stream.f) | Main Fortran benchmark. | Build with the accompanying timing support as described upstream. |
| [mysecond.c](mysecond.c) | Timing support for STREAM builds. | Compiled as part of the appropriate C/Fortran build target. |
| [HISTORY.txt](HISTORY.txt) | Upstream change history. | Reference only. |
| [Howtoues.txt](Howtoues.txt) | Bundled upstream usage notes. | Reference only. |

## References

- [Upstream build and measurement guide](README)
- [Original STREAM terms](LICENSE.txt)
