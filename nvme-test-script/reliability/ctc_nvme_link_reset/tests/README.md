# Link Reset offline tests

The test suite uses local fixtures to exercise identity checks, slot power sequencing, I/O validity and retry/resume logic.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [test_link_reset.py](test_link_reset.py) | Tests the Python Link Reset runner. | From the package root use `python3 -m unittest discover -s tests`. Test fixtures simulate hardware interactions. |
