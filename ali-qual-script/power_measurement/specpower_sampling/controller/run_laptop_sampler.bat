@echo off
rem Launcher for the laptop instrument sampler (WT310E COM6 + TEMPerX232 COM8)
cd /d %~dp0
python laptop_sampler.py
pause
