# -*- coding: utf-8 -*-
"""撤回我 08:5x 对行52 目录的"补齐"，把目录还原成另一会话 21:51 收口后的状态；只删我加的文件。"""
import shutil
from pathlib import Path

CASE = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\22、性能测试\HDD性能测试\1、满盘直通模式性能测试\20261022_host176_12JBOD")

to_remove = [
    CASE / "公共配置及前后快照" / "lsblk_after.json",
    CASE / "公共配置及前后快照" / "lsblk_before.json",
    CASE / "公共配置及前后快照" / "hdd_fio_test.sh",
    CASE / "公共配置及前后快照" / "launch_jbod.sh",
    CASE / "公共配置及前后快照" / "worker_jbod.sh",
    CASE / "公共配置及前后快照" / "analyze_jbod_20261022.py",
    CASE / "公共配置及前后快照" / "remote176_jbod.py",
    CASE / "运行记录" / "smoke_verdict.txt",
    CASE / "missing_points.txt",
    CASE / "执行记录.md",
    CASE / "SHA256SUMS.txt",
]

removed = []
for p in to_remove:
    if p.exists():
        p.unlink()
        removed.append(str(p.relative_to(CASE)))

keep = CASE / "结果说明_他会话简版_20261022_2151.md"
target = CASE / "结果说明.md"
if keep.exists():
    if target.exists():
        target.unlink()
    shutil.move(str(keep), str(target))
    print("RESTORED_OTHER_RESULT_MD", target.stat().st_size)

print("REMOVED", len(removed))
for r in removed:
    print("  -", r)
