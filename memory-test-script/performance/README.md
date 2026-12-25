# Memory bandwidth and latency

Select a STREAM runner by platform/placement or select the MLC package for latency testing.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [stream_30runs.sh](stream_30runs.sh) | Repeats a specified STREAM run and extracts bandwidth summaries. | `bash stream_30runs.sh <path-to-hygon-stream/run.sh> <output-dir>`. Set `N` for a different number of iterations. The default is 30. |

## Subdirectories

- [Hygon STREAM launchers](hygon-stream/README.md)
- [海光Stream测试工具](pc_perf_stream_v1.10/README.md)
- [Intel MLC and STREAM](perf_intel_mlc/README.md)
