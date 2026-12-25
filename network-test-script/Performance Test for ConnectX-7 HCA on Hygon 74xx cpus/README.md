# ConnectX-7 HCA on Hygon 74xx

These paired scripts require a Linux test pair, matching RDMA tools and explicitly assigned NIC ports. They can configure IP addresses on the test interfaces.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [HCA_iperf_stress.sh](HCA_iperf_stress.sh) | Runs dual-port iperf load with NUMA-aware placement. | Review the configured ports and `usage` options, then start the peer and client roles with the matching settings. |
| [rdma_server.sh](rdma_server.sh) | Configures the RDMA peer and runs the required server side. | Set the peer-side interfaces and IPs, then `sudo bash rdma_server.sh` before the client. |
| [rdma_client.sh](rdma_client.sh) | Runs the RDMA case against the configured peer. | Set the client interfaces and peer address, then `sudo bash rdma_client.sh`. |
