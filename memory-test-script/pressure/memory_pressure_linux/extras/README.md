# Sequenced pressure helper

Companion to the supervised package. It runs the remaining formal cases in order and pauses when captured evidence requires review.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run_remaining_pressure.py](run_remaining_pressure.py) | Coordinates the pending formal cases (`00009.01` `eccmem`, `00010.01` `stressapptest`) for its original test plan. | Review its project paths and case selection before using it on an assigned test machine with the complete package. |
| [run_all_pressure.py](run_all_pressure.py) | Sequential formal pressure runner for all three cases (`00008.01` `memtester` -> `00009.01` `eccmem` -> `00010.01` `stressapptest`, 10800 s each), with `N/A`-safe archive naming and automatic ECC/SEL/dmesg pause checks. | Copy into the deployed `memory_pressure_linux/` root alongside `memory_suite.py`, prepare `target.json` and tightened BIOS settings, and launch in `tmux` with `.venv/bin/python3 -u run_all_pressure.py`. |
