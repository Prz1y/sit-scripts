from openpyxl import load_workbook
import sys
from zipfile import ZipFile
p=sys.argv[1]
w=load_workbook(p, read_only=False, data_only=False)
print('SHEETS',w.sheetnames)
for s in w:
    print('SHEET',s.title,'DIM',s.max_row,s.max_column)
    for row in s.iter_rows(min_row=1,max_row=min(15,s.max_row)):
        print([(c.coordinate,c.value,c.style_id) for c in row if c.value is not None])
    print('MERGES',list(s.merged_cells.ranges)[:15])
with ZipFile(p) as z:
    print('ZIP_PARTS',z.namelist())
