from pathlib import Path
import csv
import json
import shutil
import hashlib
import re

base=Path(__file__).parent
project=Path('D:/working2/9月/MH221-5T机型上灵达raid卡3260新固件测试/10i')
source=base/'source_176/hdd_vd_perf'
run=source/'hdd_fio_20261014_165019'
workbook=project/'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
backup=base/'归档前备份'
backup.mkdir(exist_ok=True)
shutil.copy2(workbook,backup/workbook.name)
with (run/'summary_multi.csv').open(encoding='utf-8-sig',newline='') as f:
    reader=csv.DictReader(f)
    fields=reader.fieldnames
    rows=list(reader)
mapping=[('RAID0','sdb',0,53,'2、满盘RAID0模式性能测试'),('RAID1','sde',3,54,'3、RAID1模式性能测试'),('RAID5','sdc',1,55,'4、RAID5模式性能测试'),('RAID10','sdd',2,56,'5、RAID10模式性能测试')]
headers=['模式','块大小','并发数','队列深度','设备','IOPS','带宽（MB/s）','平均延迟（ms）','最小延迟（ms）','最大延迟（ms）','P99.99延迟（ms）']
plans=[]
for mode,disk,vd,row,folder in mapping:
    found=re.search(r'PDs for VD '+str(vd)+r':.*?OS Drive Name\s*=\s*(/dev/\w+)',(source/'baseline_20261014_1647/vd_before.txt').read_text(),re.S)
    assert found and found.group(1)=='/dev/'+disk,(mode,'mapping mismatch')
    dest=project/'22、性能测试/HDD性能测试'/folder/'20261014_165019_176四VD并发'
    dest.mkdir(parents=True,exist_ok=False)
    selected=[r for r in rows if r['disk']==disk]
    assert len(selected)==24
    jsons=sorted((run/'json').glob('*_'+disk+'.json'))
    jobs=sorted((run/'jobfile').glob('*_'+disk+'.fio'))
    assert len(jsons)==len(jobs)==24
    for p in jsons:
        data=json.loads(p.read_text())
        assert len(data['jobs'])==1 and data['jobs'][0]['error']==0
    for dirname,files in [('json',jsons),('jobfile',jobs)]:
        (dest/dirname).mkdir()
        for p in files:shutil.copy2(p,dest/dirname/p.name)
    with (dest/'性能汇总_原始.csv').open('w',encoding='utf-8-sig',newline='') as f:
        writer=csv.DictWriter(f,fieldnames=fields);writer.writeheader();writer.writerows(selected)
    logs=dest/'运行记录';logs.mkdir()
    for p in (run/'logs').iterdir():
        if not p.is_file():continue
        if p.name=='run.log':
            lines=[line for line in p.read_text(errors='replace').splitlines() if disk in line or 'test done' in line]
            (logs/'本RAID运行摘录.log').write_text('\n'.join(lines)+'\n',encoding='utf-8')
        else:shutil.copy2(p,logs/p.name)
    shared=dest/'公共配置及前后快照';shared.mkdir()
    for p in (source/'baseline_20261014_1647').iterdir():
        if p.is_file():shutil.copy2(p,shared/p.name)
    for name in ['hdd_fio_test.sh','hdd_fio_vd_176_multi.conf','launch_full.sh','launch_full.log']:
        shutil.copy2(source/name,shared/name)
    note=f'''# {mode} 性能测试结果

## 测试范围与结果

- 对应用例：HDD性能测试，第 {row} 行，{folder}。
- 来源：176；控制器 3260-10i；固件 2.7.0.22。
- 运行标识：hdd_fio_20261014_165019；2026-10-14 16:50:19 至 19:02:44。
- 设备映射：/c1/v{vd}，/dev/{disk}，{mode}。映射依据为公共配置及前后快照/vd_before.txt。
- 四种 RAID 同时运行，本目录只包含 {mode} 的 24 个测试点；24 份原始 fio JSON 和 24 份 jobfile 均齐全。
- 本类执行结果：24/24 完成，fio job error 全部为 0。整轮 OK=96、SKIP=0、FAIL=0、WRAPPER_EXIT_CODE=0。
- 测试前后 12 块物理盘的 36 个 Media/Other/Predictive 错误计数字段无增量。
- 完整用例判定：待判定。尚无经确认的硬盘 SPEC、RAID 理论性能阈值和带宽瓶颈验收结论，不能仅凭脚本完成标为性能 PASS。
- 本轮仅为多盘并发测试，不含满盘直通测试；报告器列出的单盘 1152 个缺失点属于本轮未安排的单盘矩阵。

## 文件说明

- 性能测试结果.xlsx：本 RAID 的 24 行性能数据，中文表头。
- 性能汇总_原始.csv：从原汇总按设备筛选，保留原字段和数值。
- json、jobfile：本 RAID 原始文件，按字节复制。
- 运行记录：本 RAID 的运行日志摘录及共用采集日志。
- 公共配置及前后快照：四 RAID 共用配置、启动日志和原始 VD/PD 快照，保留并发背景。
- SHA256SUMS.txt：本目录文件校验清单；原始文件均可与完整下载的远端清单核对。
'''
    (dest/'结果说明.md').write_text(note,encoding='utf-8')
    values=[]
    for r in selected:
        values.append([r[fields[0]],r['bs'],int(r['numjobs']),int(r['iodepth']),'/dev/'+disk]+[float(r[k]) for k in fields[5:]])
    relative=str(dest.relative_to(project))
    plans.append({'mode':mode,'disk':disk,'vd':vd,'row':row,'folder':str(dest),'relative':relative,'headers':headers,'values':values,'note':f'{mode}：24/24完成，fio错误0。\n四VD并发；SPEC/理论值待判定。\n2026-10-14，176。'})
(base/'classification_plan.json').write_text(json.dumps(plans,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps([{'mode':p['mode'],'points':len(p['values']),'row':p['row']} for p in plans],ensure_ascii=False))
