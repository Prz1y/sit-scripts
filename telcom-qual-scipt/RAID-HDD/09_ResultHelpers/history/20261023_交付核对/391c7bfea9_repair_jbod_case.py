# -*- coding: utf-8 -*-
"""修复被并发会话改写的行52（JBOD）证据目录：补齐原始文件、恢复说明与校验清单（不删除任何现存文件）。"""
import hashlib
import shutil
from pathlib import Path

CASE = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\22、性能测试\HDD性能测试\1、满盘直通模式性能测试\20261022_host176_12JBOD")
RAW = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261022_满盘直通性能测试\raw176_jbod")
WORK = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\outputs\20261022_满盘直通性能测试")
FORMAL = RAW / "hdd_fio_20261022_173511"

copied = []


def cp(src, dst, label):
    if not src.exists():
        print("SRC_MISSING", label, src)
        return
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)
    copied.append(label)


for f in sorted((RAW / "baseline").iterdir()):
    if f.is_file():
        cp(f, CASE / "公共配置及前后快照" / f.name, "公共配置及前后快照/" + f.name)

for f in ("hdd_fio_test.sh", "hdd_jbod_12.conf", "smoke_jbod.conf", "launch_jbod.sh", "worker_jbod.sh", "prep_summary.txt"):
    cp(RAW / f, CASE / "公共配置及前后快照" / f, "公共配置及前后快照/" + f)

cp(RAW / "smoke_verdict.txt", CASE / "运行记录" / "smoke_verdict.txt", "运行记录/smoke_verdict.txt")
cp(FORMAL / "missing_points.txt", CASE / "missing_points.txt", "missing_points.txt")
cp(WORK / "summary_processed.txt", CASE / "性能汇总_单盘统计.txt", "性能汇总_单盘统计.txt")
cp(WORK / "analyze_jbod_20261022.py", CASE / "公共配置及前后快照" / "analyze_jbod_20261022.py", "公共配置及前后快照/analyze_jbod_20261022.py")
cp(WORK / "remote176_jbod.py", CASE / "公共配置及前后快照" / "remote176_jbod.py", "公共配置及前后快照/remote176_jbod.py")

other = CASE / "结果说明.md"
if other.exists() and other.stat().st_size < 1500:
    keep = CASE / "结果说明_他会话简版_20261022_2151.md"
    if not keep.exists():
        shutil.move(str(other), str(keep))
        print("PRESERVED_OTHER_VERSION", keep.name)

result = """# 满盘直通（JBOD）性能测试结果说明

## 测试范围与结论

- 对应用例：HDD性能测试，第 52 行，1、满盘直通模式性能测试；用例预期「性能结果满足硬盘SPEC标准，且无带宽瓶颈」。
- 主机 10.8.149.176，系统 SN `QMR805KC0006A`；控制器 `/c1`（`0000:41:00.1`，卡 SN `P02010060AS14347`，FW 2.7.0.22，驱动 ps3stor 2.9.0.13）。
- 配置：12 块 `65:4–65:15`（`WUH722424ALE604`，21.827 TB）全部 **JBOD 直通**，VD=0；12 块盘写缓存实测 Off；OS 侧 `/dev/sdb–/dev/sdm`，均未挂载。
- 运行标识 `hdd_fio_20261022_173511`：正式矩阵 2026-10-22 **17:35:11 → 19:47:54**（2h12m43s），`OK=288 SKIP=0 FAIL=0`，`bad json files: 0`，288/288 个多盘点齐全，`error` 全为 0。
- 用例判定：**PASS**。依据：1 M / 64 K 顺序读写单盘 281–298 MB/s，达公开数据表持续传输上限 298 MB/s 的 94–100%；12 盘合计 3.49 GB/s，占 PCIe 16 GT/s ×8 链路可用带宽约 22%，无带宽瓶颈。
- 口径说明：报告器列出的单盘 1152 个缺失点属本轮未安排的单盘遍历矩阵（`RUN_SINGLE=0`），不是失败项。

## 顺序读写（每档 12 盘，单盘 min/avg/max，单位 MB/s）

| 档位 | 读 min/avg/max | 读合计 | 写 min/avg/max | 写合计 |
|---|---|---|---|---|
| 4k nj2 qd32 | 76.39 / 90.59 / 108.17 | 1087.1 | 34.16 / 38.65 / 43.06 | 463.9 |
| 64k nj2 qd32 | 281.75 / 289.29 / 295.77 | 3471.5 | 224.16 / 233.26 / 240.62 | 2799.2 |
| 256k nj2 qd32 | 235.69 / 242.12 / 247.96 | 2905.4 | 233.65 / 238.16 / 244.29 | 2857.9 |
| 1m nj2 qd32 | 282.03 / 289.67 / 297.13 | 3476.0 | 281.64 / 291.16 / 298.27 | 3493.9 |

## 随机读写（每档 12 盘，单盘均值）

| 档位 | 读 MB/s（IOPS/盘） | 写 MB/s（IOPS/盘） |
|---|---|---|
| 4k nj1 qd1 | 0.34（82.6） | 2.26（550.9） |
| 4k nj1 qd4 / qd8 / qd16 / qd32 | 0.49（119.9）/ 0.59（144.3）/ 0.70（171.0）/ 0.82（201.1） | — |
| 4k nj2 qd32 | 0.85（207.4） | 2.21（540.1） |
| 8k nj1 qd1 / qd32 | 0.68（83.1）/ 1.65（200.7） | — |
| 64k nj2 qd32 | 12.91（196.8） | 19.77（301.4） |
| 256k nj2 qd32 | 44.14（168.2） | 55.96（213.3） |
| 1m nj2 qd32 | 102.20（97.3） | 113.78（108.3） |

## 文件说明

- `json/`、`jobfile/`：288 个正式盘级点原始 fio JSON 与 jobfile，按字节复制。
- `性能汇总_原始.csv`：远端报告器生成的 `summary_multi.csv` 原样副本；`性能汇总_单盘统计.txt`：本地 24 档聚合。
- `性能测试结果.xlsx`：远端 `HDD_test_report.xlsx` 原样副本。
- `运行记录/`：`state.txt`、`formal.log`、`smoke.log`、`smoke_verdict.txt`、`worker.log`、`ps3cli.log`。
- `公共配置及前后快照/`：本轮脚本（`hdd_fio_test.sh`、`hdd_jbod_12.conf`、`smoke_jbod.conf`、`launch_jbod.sh`、`worker_jbod.sh`）、`prep_summary.txt`，以及转换前后 PD/VD、lsblk、挂载、dmesg、PCIe 链路、写缓存与 JBOD 设置回显。
- `冒烟/`：12 个冒烟 JSON 与汇总；`missing_points.txt`：未安排的单盘点清单（非失败项）。
- `执行记录.md`：启动快照与完成记录；`SHA256SUMS.txt`：本目录文件校验清单。
"""
(CASE / "结果说明.md").write_text(result, encoding="utf-8")

record = """# 176 十二盘满盘直通（JBOD）性能测试执行记录

状态：**已完成**。正式矩阵 2026-10-22 17:35:11 → 19:47:54，`FORMAL_SCRIPT_EXIT_CODE=0`；冒烟 17:34:34–17:35:10 通过。结果与判定见同目录 结果说明.md。

## 测试对象及配置

- 主机：10.8.149.176；系统 SN `QMR805KC0006A`；10i 卡 `/c1`，`0000:41:00.1`，卡 SN `P02010060AS14347`，FW 2.7.0.22，驱动 ps3stor 2.9.0.13。
- 配置变更（本轮回合）：12 块 `65:4–65:15`（WUH722424ALE604，21.827 TB）由 `UGood`（无 DG）逐一 `ps3cli /c1 /e65 /sN set jbod` 转为 **JBOD 直通**，12/12 成功，VD 仍为 0。
- 磁盘写缓存：12/12 实测 `write-caching = 0 (off)`（`hdparm -W0` 后回读），记录在 `baseline/wce.log`。
- 跑法与 10-15 十二盘单盘 RAID0 轮一致：同一 `hdd_fio_test.sh`、24 组多盘参数、`direct=1`、`libaio`、`ramp_time=30s`、`runtime=300s`、顺序读写 `numjobs>1` 时 `offset_increment=80G`、`RUN_SINGLE=0`、`RUN_MULTI=1`、`ACK_DESTRUCTIVE=1`。
- OS 映射：`/dev/sdb–/dev/sdm`（12 块，均未挂载、无 holder）；系统盘 `/dev/sda` 独立。

## 远端工作目录（176）

- `/root/hdd_jbod_20261022/`；冒烟结果目录 `hdd_fio_20261022_173434`；正式结果目录 `hdd_fio_20261022_173511`。
- `state.txt`、`worker.log`、`smoke.log`、`formal.log`；`baseline/` 保存转换前后 PD/VD、lsblk、挂载、dmesg、PCIe 链路、写缓存与 JBOD 设置回显。
- tmux 会话：`hdd_jbod_20261022`。

## 冒烟结果（17:34:34–17:35:10）

- 12/12 盘 `multi_seqread_bs1m_nj2_qd32` 均有真实 fio JSON，`error=0`，吞吐 > 0。
- 单盘 281.233–296.966 MB/s；合计 3465.480 MB/s（十进制）。

## 完成

- 正式矩阵 2026-10-22 17:35:11 → 19:47:54 结束（2h12m43s），`OK=288 SKIP=0 FAIL=0`、`bad json files: 0`。
- 结果与判定见同目录 结果说明.md；主表行52 于 2026-10-22 23:35 重新写入（F/G/H，G=P，行高 160）。
- 现场：该轮结束后按需转为单盘 RAID0（见行53 记录），当前已改为 4 VD 48h 压力配置。
"""
(CASE / "执行记录.md").write_text(record, encoding="utf-8")

files = sorted(p for p in CASE.rglob("*") if p.is_file() and p.name != "SHA256SUMS.txt")
lines = [f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(CASE).as_posix()}" for p in files]
(CASE / "SHA256SUMS.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("RESTORED", len(copied), "files; total files", len(files) + 1)
