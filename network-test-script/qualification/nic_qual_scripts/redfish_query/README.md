# Redfish NIC inventory

Uses BMC Redfish GET requests to collect adapter or port details. Supply the assigned endpoint and credentials using the CLI or BMC_IP, BMC_USER and BMC_PASS.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [redfish_nic.py](redfish_nic.py) | Lists NetworkAdapters and OEM NIC inventory on the chassis. | `python3 redfish_nic.py --host <bmc-host> --user <user>` with the matching credential provision. |
| [redfish_nic_ports.py](redfish_nic_ports.py) | Lists NetworkPorts for the discovered adapters. | `python3 redfish_nic_ports.py --host <bmc-host> --user <user>` with the matching credential provision. |
