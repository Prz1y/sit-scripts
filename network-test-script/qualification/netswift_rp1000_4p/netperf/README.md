# RP1000 four-port Ethernet performance

Select the RP1000 configuration after matching the client and server interface names. Use netperf on both assigned hosts. The runner tunes the test ports and includes probe, smoke, formal and log-review actions.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nic_perf_test_rp1000_4p.sh](nic_perf_test_rp1000_4p.sh) | Runs the RP1000 Ethernet case matrix. | After configuration use `bash nic_perf_test_rp1000_4p.sh probe` and the matching `smoke` or formal case mode. |
| [build_netperf.sh](build_netperf.sh) | Builds the pinned netperf sources for the test. | `bash build_netperf.sh <source.tar.gz> <install-root>`. |
| [cx6_stream_worker.py](cx6_stream_worker.py) | Shared traffic worker used by the RP1000 shell runner. | Called by the runner. Keep the worker and the selected profile together. |
