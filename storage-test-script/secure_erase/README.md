# ATA HDD secure erase

This destructive verifier uses hdparm, captures command output, and examines the selected HDD after security erase.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [hdd_secure_erase_verifier.sh](hdd_secure_erase_verifier.sh) | Runs ATA secure erase and verification with terminal output captured. | In the test copy set `DEVICE` to the verified test drive and provide `HD_ERASE_PASS` before `sudo bash hdd_secure_erase_verifier.sh`. The shipped device is a fixed example. Review `secure_erase_test.log`. |
