#!/usr/bin/env python3
# -*- coding: utf-8 -*-
import sys, os, time
ECCMEM_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "common-all-all-server-hw-eccmem")
sys.path.insert(0, ECCMEM_DIR)
os.chdir(ECCMEM_DIR)
from libcommon import config as cfg
from memscan import mem_region, access_memory

args = {"p_num": 4}
print("=== start mem_scan ===")
t0 = time.time()
regions = mem_region.get_memory_region()
print("mem regions count:", len(regions))
print("first 3:", regions[:3])
access_memory.mem_scan(args, regions)
print("=== mem_scan done, elapsed %.1fs ===" % (time.time() - t0))
