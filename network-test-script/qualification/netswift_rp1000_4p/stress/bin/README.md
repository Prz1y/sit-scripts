# RP1000 multi-IP traffic helper

Keep this helper in the stress suite's `bin/` directory. Note: this folder does not include a bundled `iperf2` binary; supply the path via `--iperf-bin` (or the profile's `iperf_binary`).

## Options

`python3 bin/multi_ip_iperf2.py` accepts:
- `--role {server,client}` (required)
- `--iperf-bin <path>` (required)
- `--pair <server_ip|client_ip|port>` (required, repeatable)
- `--window <size>` (default `512k`)
- `--duration <seconds>` (default `30`)
- `--streams-per-pair <count>` (default `1`)
- `--txstart-time <value>` (optional, passed to `iperf2` client)

Emits aggregated `[SUM]` 2-second interval lines to stdout and exits `0` only if all child `iperf2` processes exit `0`.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [multi_ip_iperf2.py](multi_ip_iperf2.py) | Aggregates multiple bound `iperf2` sessions across IP pairs into combined `[SUM]` intervals. | Run `python3 bin/multi_ip_iperf2.py --help` from the stress suite root to inspect flags. |
