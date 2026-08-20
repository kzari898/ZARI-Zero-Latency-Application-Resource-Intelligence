@echo off
title Z.A.R.I. Data Collector - Uninstall
cd /d "%~dp0"

echo.
echo ======================================================
echo    Z.A.R.I. Data Collector - 1-Click Uninstall
echo ======================================================
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1"

echo.
pause
