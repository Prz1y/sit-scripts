# xGMI support modules

These modules and configuration are loaded by the xGMI runner. Keep the package layout when deploying the test.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [__init__.py](__init__.py) | Initializes the SITLib package namespace. | Imported by the xGMI modules. |
| [utils.py](utils.py) | Provides xGMI configuration and command helpers. | Used by `../run.py` to read its settings and run supporting commands. |
| [black_white.py](black_white.py) | Classifies matching entries in system log evidence. | Review the runner and blacklist/whitelist settings for the log review path. |

## References

- [xGMI run procedure](../README.md)
