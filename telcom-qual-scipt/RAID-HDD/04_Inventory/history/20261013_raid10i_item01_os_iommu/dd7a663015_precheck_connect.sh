#!/bin/bash
set -u
timeout 30s /usr/bin/sshpass -e /usr/bin/ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 root@10.8.149.176 'ps -eo pid,ppid,comm,etimes'
