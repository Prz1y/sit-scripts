# HygonMemCert deployment and run

Use the HygonMemCert V0.1.7 distribution supplied by the vendor on the approved machine. The vendor ZIP, MSR tools and assigned license are required separately.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [deploy-hygonmemcert.sh](deploy-hygonmemcert.sh) | Installs the prepared package and vendor prerequisites in the case layout. | Review the two uploaded artifact paths in the header and run on the assigned SUT using the vendor strategy. |
| [start-hygonmemcert.sh](start-hygonmemcert.sh) | Starts the configured vendor auto run under tmux. | Save the assigned license through the vendor tool before `sudo bash start-hygonmemcert.sh`. |
| [verify-hygonmemcert.sh](verify-hygonmemcert.sh) | Takes a read-only deployment verification snapshot. | `bash verify-hygonmemcert.sh <sut-host>` from the authorized controller with the expected access. |

## References

- [Case strategy, prerequisites and close-out](HygonMemCert_AVL%E6%B5%8B%E8%AF%95%E7%AD%96%E7%95%A5_v2_20261125.md)
