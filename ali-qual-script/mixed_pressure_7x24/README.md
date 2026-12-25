# Mixed 7×24 pressure

Runs background machine and storage loads under one launcher. The storage path can partition and format the configured disks.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [mixed_pressure_7x24.sh](mixed_pressure_7x24.sh) | Starts, checks or stops the project pressure job. | Configure the case as shown in the guide. Use `bash mixed_pressure_7x24.sh status` to inspect state, `start` to launch on the assigned machine, and `stop` to close its runner. |

## References

- [Original workflow, configuration and evidence paths](mixed_pressure_7x24_usage.md)
- [Example case configuration](mixed_pressure.conf.example)
