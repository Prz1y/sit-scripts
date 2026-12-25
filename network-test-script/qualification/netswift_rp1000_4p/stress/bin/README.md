# RP1000 multi-IP traffic helper

Keep this helper in the stress suite's bin directory alongside the selected traffic tool.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [multi_ip_iperf2.py](multi_ip_iperf2.py) | Aggregates multiple bound iperf2 sessions for the multi-IP workload. | The controller supplies role, interface pairs, duration and stream settings. For option inspection use `python3 bin/multi_ip_iperf2.py --help` from the package root. |
