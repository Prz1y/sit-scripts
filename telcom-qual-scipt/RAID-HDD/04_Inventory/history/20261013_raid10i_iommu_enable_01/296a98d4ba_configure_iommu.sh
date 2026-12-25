#!/bin/bash
set -euo pipefail
export LC_ALL=C
if pgrep -x fio >/dev/null || pgrep -f '[c]tyun_reboot_script|[s]tressapptest|[m]emtester' >/dev/null; then
    printf 'STOP: validation workload is active\n'
    exit 20
fi
cfg=$(readlink -f /etc/grub2-efi.cfg)
[ "$cfg" = /boot/efi/EFI/ctyunos/grub.cfg ]
stamp=$(date +%Y%m%d_%H%M%S)
backup=/root/codex_backups/iommu_$stamp
mkdir -p "$backup"
cp -a /etc/default/grub "$backup/default_grub"
cp -a "$cfg" "$backup/grub.cfg"
if [ -e /boot/grub2/grubenv ]; then cp -aL /boot/grub2/grubenv "$backup/grubenv"; fi
printf 'BACKUP_DIR=%s\n' "$backup"
rollback() {
    cp -a "$backup/default_grub" /etc/default/grub
    cp -a "$backup/grub.cfg" "$cfg"
    if [ -f "$backup/grubenv" ]; then cp -a "$backup/grubenv" /boot/grub2/grubenv; fi
    printf 'Configuration restored after error; no reboot issued.\n'
}
trap rollback ERR
python3 - /etc/default/grub <<'PY'
from pathlib import Path
import re, sys
p = Path(sys.argv[1])
s = p.read_text()
m = re.search(r'^GRUB_CMDLINE_LINUX="([^"\n]*)"$', s, re.M)
if not m:
    raise SystemExit('Unsupported GRUB_CMDLINE_LINUX format')
args = m.group(1).split()
for desired in ('iommu=pt', 'amd_iommu=on'):
    key = desired.split('=')[0] + '='
    existing = [a for a in args if a.startswith(key)]
    if existing and existing != [desired]:
        raise SystemExit('Conflicting existing IOMMU argument')
    if not existing:
        args.append(desired)
s = s[:m.start()] + 'GRUB_CMDLINE_LINUX="' + ' '.join(args) + '"' + s[m.end():]
p.write_text(s)
PY
candidate="$cfg.codex_candidate_$stamp"
grub2-mkconfig -o "$candidate"
grub2-script-check "$candidate"
grep -F "vmlinuz-$(uname -r)" "$candidate" | grep -F 'iommu=pt amd_iommu=on'
cp -a "$candidate" "$cfg"
sync
printf '[Configured default arguments]\n'
grep '^GRUB_CMDLINE_LINUX=' /etc/default/grub
printf '[Generated boot entries]\n'
grep -nE '^[[:space:]]*linux' "$cfg"
printf '[Backup hashes]\n'
sha256sum "$backup/default_grub" "$backup/grub.cfg"
printf 'CONFIGURATION_PASS\n'
