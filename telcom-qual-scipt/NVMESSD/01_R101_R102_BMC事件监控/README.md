# R101 and R102 BMC NVMe events

Monitors NVMe inventory and BMC SEL around the assigned physical insertion/removal observations.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [monitor.sh](monitor.sh) | Captures BMC/OS event evidence for the R101/R102 window. | Configure the assigned NVMe/BMC access and start on the designated machine before the operator reports the insertion/removal. Keep the pre/post evidence logs. |
