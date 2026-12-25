#!/bin/bash
printf 'MONITOR_SESSION\n';tmux has-session -t item09_spare_rebuild_85
printf 'MONITOR_INITIAL_STATE\n';cat /root/ps3cli_item09_spare_85_20261014_1053/STATUS.txt