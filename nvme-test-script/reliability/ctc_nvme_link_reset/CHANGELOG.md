# Change history

## 1.3 2026-11-09

The v1.2 smoke eliminated the delayed-interruption data diagnostics. All eight
mixed-job JSON reports have error=0, but the runner rejected process exit 128.
fio 3.29 backend.c sig_int() deliberately sets exit_value=128. Accept it only
for a process group that this runner actually signalled inside the deliberate
cut window, with a valid fio JSON result and no verification error. Unknown
exit codes, an unowned interrupt and EILSEQ remain failures.
Source: https://github.com/axboe/fio/blob/fio-3.29/backend.c#L73-L85

## 1.2 2026-11-09

Real smoke exposed a timing defect: the v1.1 runner waited until every selected
slot was off before interrupting all fio jobs. Some fio instances continued
against removed namespaces and produced invalid-buffer verification diagnostics
or offline-device errors. Independent full 64-MiB readback on all eight selected
serials and the same offset-pattern mixed workload on tmpfs passed afterward.
Interrupt each target fio immediately after its own sysfs power-off request is
acknowledged; continue measuring the actual off state and dwell independently.
Allow the additional offline-device errno values ENXIO/ENOSPC only inside that
deliberate cut window. Verification error 84 remains a failure in every phase.
Retain the unsuccessful v1.1 smoke as diagnostic evidence, outside formal results.

## 1.1 2026-11-09

User correction: an active iperf2 network test is not an execution blocker for
this NVMe Link Reset case. The original default incorrectly treated the presence
of any iperf process as a conflict. Network workloads are now recorded separately
from blockers, without an extra permission option. Target namespace occupancy,
storage-test processes, controller identity and slot-power domain checks remain
in force. The v1.0 validation records retain their original observations.
