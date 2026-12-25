# NIC stress support modules

These Python modules are internal dependencies of the parent NIC stress suite. Deploy the controller and agent with the matching lib directory and use the parent launcher's CLI.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [__init__.py](__init__.py) | Declares the Python package. | Imported by the local controller and agent. |
| [affinity.py](affinity.py) | Chooses CPUs and applies the NIC workload's placement model. | Used by the controller and tuning paths. |
| [bonding.py](bonding.py) | Implements bond setup, inspection and cleanup for selected cases. | Called by bond cases through the controller and agent. |
| [common.py](common.py) | Handles logging, timestamps, state and other runner utilities. | Imported by both sides of the suite. |
| [inventory.py](inventory.py) | Collects host, interface and device inventory. | Used by prechecks and evidence collection. |
| [monitoring.py](monitoring.py) | Samples workload and device observations. | Used while the controller and peer workload are active. |
| [traffic.py](traffic.py) | Plans and manages the case traffic processes. | Used by the controller/agent with the selected traffic tool. |
| [transport.py](transport.py) | Carries control requests between the test hosts. | The controller uses it for its assigned test peer. |
| [tuning.py](tuning.py) | Applies and restores selected interface and placement settings. | Called during the supported tuning and run phases. |
| [resilience.py](resilience.py) | Handles transient control failures and reconnection state. | Imported by the resilience controller and covered by the validation tests. |
