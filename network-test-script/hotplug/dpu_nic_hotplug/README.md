# DPU NIC hotplug stress

Runs inside the DPU OS to repeatedly add and remove virtual/DPU NICs via `./dpu_operation` while snapshotting DPU local logs and host IPMI logs.

## Requirements and inputs

- **`dpu_nic_hotplug_stress.sh`** (run from the directory containing `./dpu_operation`):
  - Requires root inside the DPU OS, an executable `./dpu_operation` binary (configurable via `DPU_OPERATION`), and the `IPMI_PASS` environment variable (`:?Set IPMI_PASS env var`).
  - Defaults in the script header: `ROUNDS=5`, `NIC_COUNT=32`, `DPU_OPERATION=./dpu_operation`. Review and edit `IPMI_HOST` and `IPMI_USER` placeholders/values before running; do not commit real credentials.
  - Optional dependency: `ipmitool` for host SEL/sensor/chassis capture (skipped with a warning if missing or unreachable) and `mcelog` (falls back to `/var/log/mcelog`). Reads `/var/log/messages` with fallback to `/var/log/syslog`.
  - Host `dmesg`/`messages`/`mce` collection via SSH is present only as a commented template in the script (`HOST_SSH="root@<host-mgmt-ip>"`).
- **`check_config.sh`**:
  - Targets RHEL-family hosts (`/etc/redhat-release`).
  - Dependencies: `dmidecode`, `lsscsi`, `smartctl`, `lspci`, `ip`, `ipmitool`, plus external helpers `./tools/lstopo-no-graphics` and `./tools/pci.ids` (not bundled in this repository).
  - System change: restarts the `ipmi` service (`service ipmi restart`).

## Commands

```bash
# Automated add/remove loop (sends "1" for add, "2" for remove to ./dpu_operation)
export IPMI_PASS='<ipmi-password>'
sudo -E bash dpu_nic_hotplug_stress.sh
unset IPMI_PASS

# Hardware/OS configuration snapshot (optional -a; empty arg runs the same branch)
sudo bash check_config.sh -a
```

## Output

- `dpu_nic_hotplug_stress.sh`: `./hotplug_stress_logs_<YYYYMMDD_HHMMSS>/` containing `process.log`, `dpu_<stage>/{dmesg.log,messages.log,mce.log}`, and `host_<stage>/{ipmi_sel.log,ipmi_sensor.log,ipmi_chassis_status.log}` for `baseline`, `round<N>_post_add`, `round<N>_post_remove`, and `final`. Exits `1` if any operation returns non-zero or prints `ERROR:`.
- `check_config.sh`: `./result/system_config` (rotating any previous copy to `system_config_<YYYYMMDD-HHMMSS>`), `./result/log/{mem_list,mem_size,mem_type,size_type}`, `./result/system_lstopo.txt`, and `./result/system_lspci.txt`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [dpu_nic_hotplug_stress.sh](dpu_nic_hotplug_stress.sh) | Executes `ROUNDS` x `NIC_COUNT` add/remove cycles through `./dpu_operation` and captures DPU/IPMI snapshots. | Set `IPMI_PASS`, verify `IPMI_HOST`/`IPMI_USER`/`DPU_OPERATION`, then `sudo -E bash dpu_nic_hotplug_stress.sh`. |
| [check_config.sh](check_config.sh) | Collects CPU, memory, NVMe, disk, NIC, RAID/HBA, BIOS, BMC, `lstopo`, and `lspci` inventory. | Provide `./tools/lstopo-no-graphics` and `./tools/pci.ids`, then `sudo bash check_config.sh -a`. |
