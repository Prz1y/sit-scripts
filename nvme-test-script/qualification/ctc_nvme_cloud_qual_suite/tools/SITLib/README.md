# CTC functional runner library

Keep these modules under SITLib as part of the functional tool. The operator runs run.py from the parent.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Commcheck.py](Commcheck.py) | Provides common case preparation, SMART/link checks, and log clear/collect helpers (`/var/log/messages` -> `/var/log/syslog` -> `journalctl -b --no-pager` fallback; guards `/var/log/dmesg` and `/var/log/mcelog`). | Imported by the configured cases. |
| [Messages.py](Messages.py) | Handles common result/message helpers. Note: `write_json_string`/`read_json_string` currently reference undefined `LOG_PATH` and unimported `json`. | Imported by the runner infrastructure. |
| [Mylogger.py](Mylogger.py) | Configures case and command logging. | Used by the runner to write its logs. |
| [Parameter.py](Parameter.py) | Reads the active functional test parameters. | Imported with the corresponding config.ini and CSV input layout. |
| [utils.py](utils.py) | Provides common command and data processing logic. | Imported by the runner and case modules. |
