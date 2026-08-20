@echo off
title Z.A.R.I. Data Collector Setup
cd /d "%~dp0"

echo.
echo ======================================================
echo    Z.A.R.I. Telemetry Data Collector - 1-Click Setup
echo ======================================================
echo.
echo Initializing setup...
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [ERROR] Setup encountered an issue. Please run as Administrator if required.
    echo.
)

echo.
echo Setup finished. You may close this window.
echo Press any key to exit...
pause >nul
