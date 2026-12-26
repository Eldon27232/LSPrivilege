@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
echo PICO 4 Ultra toolkit...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\setup.ps1"
echo.
pause
