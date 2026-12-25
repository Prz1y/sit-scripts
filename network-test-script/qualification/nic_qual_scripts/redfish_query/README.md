# Redfish NIC inventory

Read-only BMC Redfish `GET` scripts (HTTPS with `verify=False`, 15-second timeout) to inspect chassis network adapters and ports.

## Dependencies

- Python 3 with `requests` and `urllib3`.

## Options and environment variables

Both scripts accept the same arguments:
- `--host`: BMC IP/hostname (defaults to `BMC_IP`; required if env unset)
- `--user`: BMC username (defaults to `BMC_USER`, fallback `admin`)
- `--password`: BMC password (defaults to `BMC_PASS`; required if env unset)

Prefer passing credentials through `BMC_PASS` instead of command-line arguments:

```bash
export BMC_IP='<bmc-host>'
export BMC_USER='<bmc-user>'
export BMC_PASS='<bmc-password>'
python3 redfish_nic.py
python3 redfish_nic_ports.py
unset BMC_PASS
```

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [redfish_nic.py](redfish_nic.py) | Queries `/redfish/v1/Chassis`, `/redfish/v1/Chassis/1/NetworkAdapters` (and each member), and `/redfish/v1/Systems/1/Oem`. | `python3 redfish_nic.py --host <bmc-host> --user <bmc-user>` (with `BMC_PASS` set). |
| [redfish_nic_ports.py](redfish_nic_ports.py) | Queries `/NetworkPorts` and each port member under every discovered adapter in `/redfish/v1/Chassis/1/NetworkAdapters`. | `python3 redfish_nic_ports.py --host <bmc-host> --user <bmc-user>` (with `BMC_PASS` set). |
