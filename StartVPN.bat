@echo off
title Gnirehtet Auto-Monitor
powershell.exe -ExecutionPolicy Bypass -NoProfile -File "%~dp0AutoGnirehtet.ps1"
echo.
echo [Monitor exited]
pause
