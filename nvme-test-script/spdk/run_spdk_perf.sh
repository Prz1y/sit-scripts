#!/bin/bash
CPWD=$(cd $(dirname $0);pwd)
cd $CPWD
#spdk perf 128k seqwrite precondition for 4h
./nvme_bindcpucore_spdk.sh -s -q 1024 -t 14400

#spdk perf 128k sequential bandwidth test for 1h
./nvme_bindcpucore_spdk.sh -w -q 1024 -t 3600

#spdk perf 4k randwrite precondition for 8h
./nvme_bindcpucore_spdk.sh -r -q 1024 -t 28800

#spdk perf 4k randread latency test for 0.5h
#./nvme_bindcpucore_spdk.sh -l -q 1 -t 1800
#spdk perf 4k randwrite latency test for 0.5h
#./nvme_bindcpucore_spdk.sh -a -q 1 -t 1800

#spdk perf 4k randread iops test with binding 1 cpu coremask for 1h
./nvme_bindcpucore_spdk.sh -b -q 1024 -t 3600

#spdk perf 4k randread iops test with binding 4 cpu coremask for 1h
./nvme_bindcpucore_spdk.sh -f -q 1024 -t 3600

#spdk perf 4k randread iops test with binding 8 cpu coremask for 1h
./nvme_bindcpucore_spdk.sh -j -q 1024 -t 3600

#spdk perf 4k randwrite iops test with binding 1 cpu coremask for 1h
./nvme_bindcpucore_spdk.sh -c -q 1024 -t 3600

#spdk perf 4k randwrite iops test with binding 4 cpu coremask for 1h
./nvme_bindcpucore_spdk.sh -g -q 1024 -t 3600

#spdk perf 4k randwrite iops test with binding 8 cpu coremask for 1h
./nvme_bindcpucore_spdk.sh -k -q 1024 -t 3600
