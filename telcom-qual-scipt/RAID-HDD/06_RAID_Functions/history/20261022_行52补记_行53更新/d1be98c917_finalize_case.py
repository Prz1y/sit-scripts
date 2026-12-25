# -*- coding: utf-8 -*-
"""收尾：追加完成记录、生成用例目录 SHA256SUMS.txt。"""
import hashlib
from pathlib import Path

CASE = Path(r"D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i\22、性能测试\HDD性能测试\2、满盘RAID0模式性能测试\20261022_host176_12RAID0")

note = """
## 完成

- 正式矩阵 2026-10-22 20:36:11 → 22:48:51 结束（2h12m40s），FORMAL_SCRIPT_EXIT_CODE=0、OK=288 SKIP=0 FAIL=0、bad json files: 0。
- 结果与判定见同目录 结果说明.md；主表行53 已于 2026-10-22 23:35 写入（F/G/H，值为 P）。
- 交付口径：只用本轮结果，不并入 2026-10-15 旧轮数据。
- 现场保持 12 个单盘 RAID0（还原方式：删除 12 个 VD 后逐盘 `ps3cli /c1 /e65 /sN set good force`）。
"""
record = CASE / "执行记录.md"
text = record.read_text(encoding="utf-8")
if "## 完成" not in text:
    record.write_text(text.rstrip() + "\n" + note, encoding="utf-8")
    print("appended completion note")

files = sorted(p for p in CASE.rglob("*") if p.is_file() and p.name != "SHA256SUMS.txt")
lines = []
for p in files:
    h = hashlib.sha256(p.read_bytes()).hexdigest()
    lines.append(f"{h}  {p.relative_to(CASE).as_posix()}")
(CASE / "SHA256SUMS.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
print("checksums", len(lines))
