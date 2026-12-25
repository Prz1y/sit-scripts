import csv
import json
import sys

with open(sys.argv[1]) as source:
    result = json.load(source)
with open(sys.argv[2], 'w', newline='') as target:
    writer = csv.writer(target)
    writer.writerow(['job', 'direction', 'min_us', 'mean_us', 'max_us', 'fio_error'])
    for job in result['jobs']:
        for direction in ('read', 'write', 'trim'):
            io = job.get(direction, {})
            if not io.get('total_ios', io.get('io_bytes', 0)):
                continue
            for unit, scale in [('lat_ns', 1000), ('lat_us', 1), ('lat_ms', 0.001)]:
                if unit in io:
                    latency = io[unit]
                    break
            else:
                raise ValueError('Missing total-latency data for ' + direction)
            writer.writerow([job['jobname'], direction, latency['min'] / scale,
                             latency['mean'] / scale, latency['max'] / scale, job['error']])
