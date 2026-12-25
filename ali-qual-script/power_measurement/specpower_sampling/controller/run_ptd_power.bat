@echo off
rem Launch PTDaemon on the laptop: Yokogawa WT310E (device 49) on COM6,
rem listening on TCP 8888 for the CCS on <SUT_IP>.
rem Power log: laptop\logs\ptd_power.csv  (keep this window open for the whole run)
cd /d %~dp0\ptd_win
ptd-windows-x86.exe -p 8888 -l ..\logs\ptd_power.csv 49 COM6
pause
