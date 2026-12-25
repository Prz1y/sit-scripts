# Windows network inventory GUI

Runs ping-based inventory against a selected network range and keeps the saved scan list. Use it for assigned lab networks.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [scanner_gui.py](scanner_gui.py) | Starts the Tkinter inventory UI. | From this directory use `python scanner_gui.py` with Windows Python and Tkinter. Select the range in the GUI and use its history/export controls. |
| [IPScanner.exe](IPScanner.exe) | Packaged Windows application supplied with this folder. | Start it from Windows instead of the Python entry if using the packaged edition. Saved runs are kept in scans/. |
