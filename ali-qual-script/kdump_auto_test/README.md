# Kdump crash and recovery qualification

Runs in-band and out-of-band crash collection, checks recovery and records dump and SOL evidence. It deliberately causes a crash and reboot on the selected SUT.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [kdump_auto_test.py](kdump_auto_test.py) | Orchestrates the crash case through SSH and IPMI. | Run `python3 kdump_auto_test.py --help` on the controller. Provide `--sut-ip`, `--bmc-ip`, the required SSH/BMC authentication and `--crash-method` for the case. Use `--sol-log` when collecting console evidence. |
