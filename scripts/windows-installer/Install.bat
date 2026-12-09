@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install.ps1"
rem Success ends with a finish box; keep this window open only when something failed.
if errorlevel 1 pause
