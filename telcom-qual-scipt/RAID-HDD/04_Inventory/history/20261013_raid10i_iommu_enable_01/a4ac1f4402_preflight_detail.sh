#!/bin/bash
set -u
printf '[Interactive child script]\n'
readlink /proc/40073/fd/255 /proc/40073/cwd 2>&1 || true
printf '[Active GRUB config]\n'
readlink -f /etc/grub2-efi.cfg
sed -n '1,45p' /boot/efi/EFI/ctyunos/grub.cfg
printf '[Boot entries]\n'
grep -nE '^[[:space:]]*(menuentry|linux|linuxefi|initrd|initrdefi)' /boot/efi/EFI/ctyunos/grub.cfg
printf '[GRUB generation helper]\n'
grub2-mkconfig --help
