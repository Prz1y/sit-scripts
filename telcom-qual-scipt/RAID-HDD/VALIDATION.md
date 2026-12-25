# Collection Validation — 2026-11-06

| Check | Result |
|---|---|
| Source mapping | 1,653 source files/archive members resolve to 971 stored files; 682 duplicate sources collapsed |
| Stored payload integrity | All 1,653 mappings match the destination SHA-256 and byte count |
| Original bytes | Unadapted entries match their source hash; 13 source entries / 11 distinct Python helpers have the documented credential substitution |
| Bash syntax | 663 text shell scripts and 19 shell configurations passed `bash -n` |
| Python syntax | 247 Python files passed AST parsing |
| JavaScript syntax | 29 MJS files passed `node --check` |
| PowerShell syntax | 3 PS1 files passed the PowerShell parser |
| Vendor executables | 6 ELF files identified by magic and machine field: 3 x86_64 and 3 aarch64; original ZIP preserved |
| Credential review | No retained known literal SSH passwords; Python credential assignments and shell command/assignment candidates reviewed |

These are collection, syntax and integrity checks. Remote workloads, firmware,
RAID configuration, power operations and workbook updates were not executed.
Historical scripts retain their original dependencies and target assumptions;
syntax validity does not establish operational suitability for another machine.

The six vendor ELF programs are not shell source and were excluded from
`bash -n`. A file suffix does not determine its executable format.

`SHA256SUMS.txt` covers every delivered file except itself. `SOURCE_INDEX.csv`
contains payload provenance; `COLLECTION.json` names the selected source roots
and shared groups. Original project files remain unchanged.
