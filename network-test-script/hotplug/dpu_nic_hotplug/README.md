# DPU NIC hotplug stress

Compares pre/post device and configuration state across the assigned NIC insertion/removal rounds. It needs the matching DPU/host setup and the on-site operator.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [check_config.sh](check_config.sh) | Collects the DPU/NIC configuration evidence used by the hotplug case. | Review the configured target and run as the case's pre/post collector. |
| [dpu_nic_hotplug_stress.sh](dpu_nic_hotplug_stress.sh) | Guides the multi-NIC insert/remove stress loop and records state. | Review the scripted card count, round count and checks, then `sudo bash dpu_nic_hotplug_stress.sh` on the assigned host. |
