# HygonMemCert deployment and run

Use the HygonMemCert V0.1.7 distribution supplied by the vendor on the approved machine. The vendor ZIP, MSR tools `.deb`, and assigned license are required separately.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [deploy-hygonmemcert.sh](deploy-hygonmemcert.sh) | Installs `/root/msr-tools_1.3-4ubuntu0.1_amd64.deb`, unpacks `/root/HygonMemCert-V0.1.7.zip` to `/root/HygonMemCert-V0.1.7`, runs vendor `reset`, sets timezone to `Asia/Shanghai`, and captures `/root/dmidecode.txt`. | Upload both vendor artifacts to `/root/` first, then run as root on the assigned SUT. |
| [start-hygonmemcert.sh](start-hygonmemcert.sh) | Starts `./HygonMemCert auto` inside a detached `tmux` session named `hygonmemcert`, appending output to `auto_console.log`. | Save the assigned license and confirm `config.ini`/`hconfig.ini` before `sudo bash start-hygonmemcert.sh`. The tool reboots the host during PowerCycle and resumes automatically. |
| [verify-hygonmemcert.sh](verify-hygonmemcert.sh) | Takes a read-only deployment verification snapshot (binary, `rdmsr`, `/dev/cpu/0/msr`, timezone/NTP, `hconfig.ini`, `history`, `/root/dmidecode.txt`, target DIMM count). | `bash verify-hygonmemcert.sh <sut-host>`. |

## References

- [Case strategy, prerequisites and close-out](HygonMemCert_AVL%E6%B5%8B%E8%AF%95%E7%AD%96%E7%95%A5_v2_20261125.md)
