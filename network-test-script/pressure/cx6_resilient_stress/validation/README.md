# CX6 resilience validation

The unit tests simulate request and transport failures. The fault control tool belongs to the dedicated test environment configured for this suite.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [test_resilience.py](test_resilience.py) | Verifies ownership, control recovery and monitoring behavior using test fixtures. | From the parent run `python3 -m unittest discover -s validation`. |
| [fault_control.py](fault_control.py) | Supports the controlled fault-validation fixture. | Use with the designated fault-validation profile only when reproducing that setup. |
