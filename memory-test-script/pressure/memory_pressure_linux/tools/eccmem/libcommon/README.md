# ECC support library

These Python modules are imported by the eccmem runner. Keep `libcommon` under the same package.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [__init__.py](__init__.py) | Defines the Python package. | Imported with the ECC runner. |
| [cmder.py](cmder.py) | Runs external commands and captures status/output. | Imported by the case and memory helpers. |
| [config.py](config.py) | Reads and validates the ECC configuration. | Used with the package `eccmem.conf`. |
| [parser.py](parser.py) | Defines accepted eccmem runner options (`#!/usr/bin/env python3`). | Defaults in source: `--p_num` (`2 * core`), `--always` (`True`, note `type=bool` caveat so `--always False` evaluates to `True`), `--runtime` (`0`). |
