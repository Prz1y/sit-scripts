# ECC scanning modules

The eccmem runner uses these Python files for allocation, region selection and memory scanning.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [__init__.py](__init__.py) | Defines the memscan package. | Keep alongside the other scan modules. |
| [access_memory.py](access_memory.py) | Maps and scans physical memory regions through the kernel interface. | Called by the runner with its read/write settings. |
| [mem_region.py](mem_region.py) | Locates and selects physical memory regions to scan. | Imported through the scan workflow and system memory map. |
| [memtester_malloc.py](memtester_malloc.py) | Sizes and launches the memtester preparation loads. | The runner calls it for the configured number of processes and needs the matching memtester executable. |
