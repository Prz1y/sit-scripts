from pathlib import Path
from collections import Counter
from datetime import datetime
from zoneinfo import ZoneInfo
import hashlib
import io
import json
import sys
import openpyxl

sys.stdout.reconfigure(encoding='utf-8')
ROOT = Path(r'D:\working2\9月\MH221-5T机型上灵达raid卡3260新固件测试\10i')
OUT = Path(__file__).resolve().parent
SOURCE = ROOT / 'SAS卡RAID卡测试用例V1.0_20260624.xlsx'
TZ = ZoneInfo('Asia/Shanghai')


def dump(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, default=str) + '\n', encoding='utf-8')


data = SOURCE.read_bytes()
digest = hashlib.sha256(data).hexdigest()
observed = datetime.now(TZ).isoformat(timespec='seconds')
book = openpyxl.load_workbook(io.BytesIO(data), data_only=False)
assert book.sheetnames == ['RAID卡测试用例'], book.sheetnames
sheet = book['RAID卡测试用例']
assert sheet['G1'].value == '测试结果（P of F）'
raw = {
    'source': str(SOURCE), 'sha256': digest, 'bytes': len(data),
    'observed_at': observed, 'timezone': 'Asia/Shanghai',
    'source_modified_at': datetime.fromtimestamp(SOURCE.stat().st_mtime, TZ).isoformat(),
    'extraction': 'openpyxl read only; original nonempty cell values, no merged-cell fill',
    'sheets': [{
        'name': s.title, 'max_row': s.max_row, 'max_column': s.max_column,
        'merged_ranges': [str(r) for r in s.merged_cells.ranges],
        'cells': {c.coordinate: c.value for row in s for c in row if c.value is not None},
    } for s in book],
}


def resolved(col, row):
    cell = sheet[f'{col}{row}']
    if cell.value is not None:
        return cell.value
    for merged in sheet.merged_cells.ranges:
        if cell.coordinate in merged:
            return sheet.cell(merged.min_row, merged.min_col).value
    return None


rows = []
for r in range(2, sheet.max_row + 1):
    if not any(sheet[f'{c}{r}'].value is not None for c in 'CDE'):
        continue
    original_status = sheet[f'G{r}'].value
    status = str(original_status).strip().upper() if original_status is not None else 'blank'
    assert status in ('P', 'F', 'NA', 'blank'), (r, status)
    rows.append({
        'row': r, 'item': resolved('A', r), 'group': resolved('B', r),
        'case': resolved('C', r), 'steps': sheet[f'D{r}'].value,
        'criteria': sheet[f'E{r}'].value, 'evidence': sheet[f'F{r}'].value,
        'status_original': original_status, 'status': status,
        'remarks': sheet[f'H{r}'].value,
    })
counts = Counter(row['status'] for row in rows)
applicable = len(rows) - counts['NA']
summary = {
    'source': str(SOURCE), 'source_sha256': digest, 'observed_at': observed,
    'sheet': sheet.title, 'range': f'A2:H{sheet.max_row}',
    'counting_rule': 'Actual C/D/E content rows; resolve merged labels only; read G directly; blank means unreported, not unexecuted',
    'content_rows': len(rows), 'counts': {k: counts[k] for k in ('P', 'F', 'NA', 'blank')},
    'applicable': applicable, 'completed': counts['P'] + counts['F'],
    'completion_percent': round((counts['P'] + counts['F']) / applicable * 100, 2),
    'pass_percent': round(counts['P'] / applicable * 100, 2),
    'blank_rows': [r for r in rows if r['status'] == 'blank'],
    'groups': [], 'rows': rows,
    'verification': {'source_unchanged_during_read': hashlib.sha256(SOURCE.read_bytes()).hexdigest() == digest},
}
for item in sorted({r['item'] for r in rows}):
    group_rows = [r for r in rows if r['item'] == item]
    cc = Counter(r['status'] for r in group_rows)
    summary['groups'].append({'item': item, 'name': group_rows[0]['group'], 'rows': [r['row'] for r in group_rows], 'counts': {k: cc[k] for k in ('P', 'F', 'NA', 'blank')}})
assert summary['verification']['source_unchanged_during_read']
assert len(rows) == sum(counts.values())
assert [r['row'] for r in summary['blank_rows']] == [36, 52, 53, 57]
dump(OUT / 'raw_workbook_cells.json', raw)
dump(OUT / 'workbook_analysis.json', summary)
print(json.dumps({k: summary[k] for k in ('source_sha256', 'observed_at', 'content_rows', 'counts', 'applicable', 'completed', 'completion_percent', 'pass_percent', 'verification')}, ensure_ascii=False))
