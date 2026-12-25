# ECC kernel mapping sources

The kernel module exposes the mapping interface used by `memscan`. The companion C tool is used by the vendor write path.

## How to use

Build from the parent using its `Makefile` and matching kernel headers (`kernel-devel` on RHEL/Fedora/Kylin or `linux-headers-$(uname -r)` on Debian/Ubuntu). Review the parent instructions before installing or loading the module on the host.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [Makefile](Makefile) | Kbuild makefile fragment for compiling `kkmmap.ko`. | Invoked by the parent `Makefile` with `M=<pwd>/kkmmap modules`. |
| [kkmmap.c](kkmmap.c) | Implements the ECC mapping kernel module. | Built by the parent installation workflow against the active Linux kernel. |
| [kkmmap.h](kkmmap.h) | Defines shared mapping data and interfaces. | Included by the C sources during compilation. |
| [memmap.c](memmap.c) | Implements the optional userspace mapping helper. | Build the matching helper for the vendor write mode. The Python read mode uses its own mapped reads. |
| `modules.order` | Gitignored kbuild artifact listing `kkmmap.ko` (generated locally on build, not tracked in Git). | Ignored during fresh builds. |
