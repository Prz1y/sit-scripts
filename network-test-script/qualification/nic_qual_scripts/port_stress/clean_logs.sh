#!/bin/bash
# clean_logs.sh - truncate all system logs on this host (files kept, contents emptied)
# Run as root: bash clean_logs.sh
set -u

echo "== truncate /var/log text logs =="
for f in messages cron maillog secure spooler boot.log firewalld \
         dnf.log dnf.librepo.log dnf.rpm.log hawkey.log dracut.log \
         rpmpkgs ctyunos-security.log; do
    if [ -f "/var/log/$f" ]; then
        : > "/var/log/$f"
        echo "  truncated /var/log/$f"
    fi
done

echo "== truncate utmp logs =="
for f in btmp lastlog wtmp; do
    if [ -f "/var/log/$f" ]; then
        : > "/var/log/$f"
        echo "  truncated /var/log/$f"
    fi
done

echo "== audit log =="
if [ -d /var/log/audit ]; then
    for f in /var/log/audit/audit.log /var/log/audit/audit.log.*; do
        [ -f "$f" ] && : > "$f" && echo "  truncated $f"
    done
fi

echo "== restart logging daemons so fd offsets reset =="
systemctl restart rsyslog 2>/dev/null && echo "  rsyslog restarted" || echo "  rsyslog restart skipped"
systemctl restart auditd 2>/dev/null && echo "  auditd restarted" || echo "  auditd restart skipped"

echo "== journal: remove active + archived, reset journald =="
journalctl --flush 2>/dev/null
rm -rf /run/log/journal/*/ 2>/dev/null
systemctl restart systemd-journald 2>/dev/null && echo "  journald restarted" || echo "  journald restart skipped"
sleep 2

echo "== verify =="
echo "  journal usage: $(journalctl --disk-usage 2>/dev/null)"
echo "  messages: $(ls -la /var/log/messages 2>/dev/null | awk '{print $5}') bytes"
echo "DONE"
