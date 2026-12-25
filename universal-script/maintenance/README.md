# OS log cleanup

This is the log cleanup task used when preparing a separate test window.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [os-log-clean.sh](os-log-clean.sh) | Clears selected OS logs and kernel log evidence. | Archive the existing evidence before `sudo bash os-log-clean.sh` on the assigned host. The script's configured list determines which logs are cleaned. |
