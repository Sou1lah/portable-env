@echo off
rem Runs windows-check.ps1 for this one time; the setting of this PC is not changed.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows-check.ps1"
pause
