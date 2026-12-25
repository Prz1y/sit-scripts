# Windows network inventory GUI

Runs ping-based discovery against an assigned subnet, saves online IP snapshots as JSON under `scans/`, and compares two scans to identify IPs that went offline (for example, after unplugging a cable).

## Requirements

- Windows host with `ping` (`ping -n 1 -w <ms>`).
- For `scanner_gui.py`: Python 3 with Tkinter (standard library only).

## Usage

Run from this directory:

```powershell
python scanner_gui.py
```

Alternatively, launch [IPScanner.exe](IPScanner.exe) directly on Windows.

- **Subnet**: accepts CIDR notation (`/16` through `/30`) or wildcard `X` octets (single IP without `/` or `X` is rejected). The default field contains an example wildcard range; replace it with the assigned lab subnet before scanning.
- **Timeout**: per-IP ping timeout in milliseconds (default `300`).
- **Threads**: worker thread count (default `64`).
- **Compare Scans**: `Compare`, `Compare Last 2`, and `Delete All Scans` operate on `scans/scan_*.json`.

## Output

Saves timestamped snapshots to `scans/scan_<YYYYMMDD_HHMMSS>.json` (relative to the script or frozen executable directory) containing `scan_time`, `subnet`, `timeout`, `total_hosts`, `online_count`, and `online_ips`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [scanner_gui.py](scanner_gui.py) | Starts the Tkinter IP scanner and scan-comparison UI. | `python scanner_gui.py` from this directory. |
| [IPScanner.exe](IPScanner.exe) | Packaged Windows build supplied with this folder. | Run directly on Windows when not using Python. |

## Known script note

In `scanner_gui.py`, clicking **Cancel** during an active scan triggers `self.root.after(0, self._scan_cancelled, results)` while `_scan_cancelled(self)` accepts no `results` argument, which raises a `TypeError` on cancel.
