# Pinned pressure-tool source archives

The `memtester` 4.3.0 and `stressapptest` 1.0.11 archives are paired with provenance JSON. These source archives are build inputs for the approved Linux target.

## Files

| File | Purpose |
| --- | --- |
| [memtester-4.3.0.tar.gz](memtester-4.3.0.tar.gz) | Upstream `memtester` 4.3.0 source tarball. |
| [memtester-4.3.0.provenance.json](memtester-4.3.0.provenance.json) | Source URL and SHA-256 provenance metadata for `memtester-4.3.0.tar.gz`. |
| [stressapptest-1.0.11.tar.gz](stressapptest-1.0.11.tar.gz) | Upstream `stressapptest` 1.0.11 source tarball. |
| [stressapptest-1.0.11.provenance.json](stressapptest-1.0.11.provenance.json) | Source URL and SHA-256 provenance metadata for `stressapptest-1.0.11.tar.gz`. |

## How to use

Follow the build steps in the original pressure-package guide. For `stressapptest`, use `../../build_stressapptest.sh` to verify provenance, compile under `build/`, and record build logs.
