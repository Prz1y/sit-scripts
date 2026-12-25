# Server validation scripts

This repository packages tools for deployment to systems under test (SUTs). It includes material generated or refined with AI assistance.

| Test area | Repository directory | Find an entry point |
| --- | --- | --- |
| Memory | [memory-test-script](memory-test-script/) | [Pressure, ECC, bandwidth, latency and qualification](docs/SCRIPT_CATALOG.md#memory) |
| NVMe SSD | [nvme-test-script](nvme-test-script/) | [Device functions, link reset, FIO and SPDK](docs/SCRIPT_CATALOG.md#nvme-ssd) |
| HDD, SATA/SAS and shared disk I/O | [storage-test-script](storage-test-script/) | [Benchmarks, pressure, hotplug and erase verification](docs/SCRIPT_CATALOG.md#hdd-satasas-and-shared-disk-io) |
| NIC, RDMA and DPU | [network-test-script](network-test-script/) | [Throughput, pressure, bonding, hotplug and diagnostics](docs/SCRIPT_CATALOG.md#network-and-dpu) |
| Server platform | [universal-script](universal-script/) | [BMC, stability, diagnostics, host pressure and SDF](docs/SCRIPT_CATALOG.md#server-platform) |
| Alibaba project tools | [ali-qual-script](ali-qual-script/) | [Storage stacks, bare-device performance, kdump and power sampling](docs/SCRIPT_CATALOG.md#alibaba-qualification) |
| Tianyi Cloud case suites | [telcom-qual-scipt](telcom-qual-scipt/) | [NVMe, RAID/HDD and NIC validation and history](docs/SCRIPT_CATALOG.md#tianyi-cloud-qualification) |
| Windows network inventory | [network-scanner](network-scanner/) | [Scanner source and packaged executable](docs/SCRIPT_CATALOG.md#windows-network-inventory) |
| Agent tools | [agent-tools](agent-tools/) | [Local handoffs and Codex desktop conversation creation](docs/SCRIPT_CATALOG.md#agent-tools) |
| Linux CI | [.github](.github/workflows/linux-ci.yml) | [Debian/Fedora workflow and CI scripts guide](.github/scripts/README.md) |

Use the [script catalog](docs/SCRIPT_CATALOG.md) to locate packages and their companions. The [source and attribution index](docs/SCRIPT_SOURCES.md) links to author credits, vendor notices and project-specific tools. For automated Debian and Fedora static checks, offline unit/CLI/parser smokes, and C/tarball micro-smokes, see [linux-ci.yml](.github/workflows/linux-ci.yml) and the [Linux CI scripts guide](.github/scripts/README.md).

Each tool directory has a README with its purpose, entry points and required inputs. Run examples from the directory named in the guide, using the assigned values in place of angle-bracket placeholders. Repository contributors and automation agents maintain these guides with the scripts under [AGENTS.md](AGENTS.md).
