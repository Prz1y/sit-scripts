# Memory bandwidth and latency

Select a STREAM runner by platform/placement or select the MLC package for latency testing.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [stream_30runs.sh](stream_30runs.sh) | Repeats a specified STREAM `run.sh` (default `/root/hygon-stream/run.sh`) with a 900s per-run timeout and extracts Copy/Scale/Add/Triad summaries and averages. | `bash stream_30runs.sh [path-to-hygon-stream/run.sh] [output-dir]`. Defaults: `N=30`, output `<run.sh dir>/stream_result_<YYYYmmdd_HHMMSS>/` (`raw/run_XX.log` and `summary.txt`). |

## Subdirectories

- [Hygon STREAM launchers](hygon-stream/README.md)
- [海光Stream测试工具](pc_perf_stream_v1.10/README.md)
- [Intel MLC and STREAM](perf_intel_mlc/README.md)
