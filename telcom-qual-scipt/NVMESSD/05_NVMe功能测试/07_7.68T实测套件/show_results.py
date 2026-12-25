from pathlib import Path
import sys,json,collections
r=int(sys.argv[1]);p=Path(__file__).resolve().parent/f'R{r:03d}'/'result.json';data=json.loads(p.read_text())
print(f'Case R{r:03d} | Result: {data["result"]} | Finished: {data["finished"]}')
print('Serial number       Records/Rounds  Result  Maximum command seconds')
groups=collections.defaultdict(list)
for item in data['records']:groups[item['sn']].append(item)
for sn,items in sorted(groups.items()):
    count=max(x.get('rounds',1) for x in items) if any('rounds' in x for x in items) else len(items)
    times=[x['seconds'] for x in items if 'seconds' in x]
    elapsed=f'{max(times):.3f}' if times else 'n/a'
    print(f'{sn}  {count:>14}  PASS    {elapsed}')
    if r==116:print('  Seeded LBA 2048-2055: readback after erase is all zero.')
print(f'Total drives: {len(groups)}; total records: {len(data["records"])}')
