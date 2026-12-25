# CTC functional modules

Enable one or more assigned cases in the parent config.ini and run the parent run.py from its own directory. Modules implement the case-specific hardware operations.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Nvme_FW_Update_Down_Stress.py](Nvme_FW_Update_Down_Stress.py) | Runs firmware upgrade/downgrade stress. | Enable the matching case and prepare the correct firmware and vendor tool package. |
| [Nvme_Log_Query_and_Collect.py](Nvme_Log_Query_and_Collect.py) | Queries and archives NVMe and system logs. | Enable the log collection section with the assigned devices. |
| [Nvme_Open_Source_Tool_Test.py](Nvme_Open_Source_Tool_Test.py) | Exercises the specified nvme-cli commands. | Set the required subcase and targets. Some commands format or reset a device. |
| [Nvme_Power_on_off_Stress.py](Nvme_Power_on_off_Stress.py) | Runs the power transition stress case. | Configure the test devices and power-control route required by that case. |
| [Nvme_Problem_Location_Log.py](Nvme_Problem_Location_Log.py) | Collects diagnostics used for problem localization. | Enable its collection case and keep the returned logs. |
| [Nvme_Secure_Erase.py](Nvme_Secure_Erase.py) | Invokes the configured secure-erase case. | Enable only for the designated test-drive identities and erase mode. |
