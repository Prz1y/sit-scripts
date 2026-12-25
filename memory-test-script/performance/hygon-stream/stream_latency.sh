#!/bin/sh

export LIBRARY_PATH=`pwd`:$LIBRARY_PATH
export LD_LIBRARY_PATH=`pwd`:$LD_LIBRARY_PATH

echo never > /sys/kernel/mm/transparent_hugepage/enabled
echo never > /sys/kernel/mm/transparent_hugepage/defrag

export OMP_NUM_THREADS=16
export O64_OMP_AFFINITY_MAP="0 4 8 12 16 20 24 28 32 36 40 44 48 52 56 60"

./stream.openmp
