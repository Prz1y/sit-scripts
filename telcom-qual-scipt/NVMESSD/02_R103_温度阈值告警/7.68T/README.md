# R103 temperature case for 7.68 TB

This is the 7.68 TB case setup. Verify the device mapping, temperature conditions and monitoring targets before starting the workload.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [probe.sh](probe.sh) | Applies the recorded load and captures temperature/BMC alert evidence for the 7.68 TB case. | Use the settings and tools in the probe on the assigned SUT with nvme-cli, FIO, stress-ng and BMC access. Read the case logs for final evidence. |
