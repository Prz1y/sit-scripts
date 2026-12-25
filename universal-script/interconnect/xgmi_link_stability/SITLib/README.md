# xGMI support modules

These modules and configuration files are loaded by the xGMI runner. Keep the package layout when deploying the test.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [__init__.py](__init__.py) | Initializes the `SITLib` package namespace. | Imported by the xGMI modules. |
| [utils.py](utils.py) | Provides xGMI configuration and command helpers. | Used by `../run.py` to read settings and run supporting commands. |
| [black_white.py](black_white.py) | Classifies matching entries in system log evidence into `black.log` / `white.log`. | Invoked by `../run.py` from `SITLib/`; checks `/var/log/messages`, then `/var/log/syslog`, then `journalctl --no-pager -o short-traditional`. Reads `keys.json` (`black_list[0]`) and `White-Black_List.csv`. |
| [keys.json](keys.json) | Keyword blacklist/whitelist rules (`black_list[0]` active; other sections reserved). | Read by `black_white.py`. |
| [White-Black_List.csv](White-Black_List.csv) | Log-explanation table mapped to matched blacklist/whitelist keywords. | Read by `black_white.py`. |

## References

- [xGMI run procedure](../README.md)
- Note: `../run.py` expects `SITLib/stressapptest-1.0.9.tar` (not bundled in this repository) if `./stressapptest-1.0.9/` is absent.
