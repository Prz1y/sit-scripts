# CTC functional runner library

Keep these modules under SITLib as part of the functional tool. The operator runs run.py from the parent.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Commcheck.py](Commcheck.py) | Provides common case preparation and validation helpers. | Imported by the configured cases. |
| [Messages.py](Messages.py) | Handles common result/message definitions. | Imported by the runner infrastructure. |
| [Mylogger.py](Mylogger.py) | Configures case and command logging. | Used by the runner to write its logs. |
| [Parameter.py](Parameter.py) | Reads the active functional test parameters. | Imported with the corresponding config.ini and CSV input layout. |
| [utils.py](utils.py) | Provides common command and data processing logic. | Imported by the runner and case modules. |
