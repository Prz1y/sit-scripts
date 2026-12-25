# Supervised ECC payload

This copy is used by the supervised pressure runner and carries its original guide. Use the matching executable and module for the target's approved run.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run.py](run.py) | Runs the vendor ECC pressure and memscan workflow. | Called by the supervised memory suite. Keep its package-relative config and source/dependency layout. |

## Subdirectories

- [ECC kernel mapping sources](kkmmap/README.md)
- [ECC support library](libcommon/README.md)
- [ECC scanning modules](memscan/README.md)

## References

- [Original package README](readme.md)
