# NVMe SPDK performance

Supply the matching SPDK build, userspace driver/hugepage configuration and assigned target BDFs. Named variants can bind devices to userspace and run write preconditioning.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [spdk_perf_multi.sh](spdk_perf_multi.sh) | Runs parallel SPDK NVMe performance with NUMA placement for Hygon 7493. | `bash spdk_perf_multi.sh -h` shows restrictions and target options. Set `-d` to the approved BDF list and review path/binding settings before the run. |
| [run_spdk_perf.sh](run_spdk_perf.sh) | Runs selected sequential/random SPDK performance and precondition stages. | Configure the executable, target and lengths under the case guide before `sudo bash run_spdk_perf.sh`. |
| [nvme_bindcpucore_spdk.sh](nvme_bindcpucore_spdk.sh) | Constructs and applies CPU placement for the SPDK test. | Review the selected PCI/NUMA pairing and use it only with the matching test targets and SPDK layout. |
