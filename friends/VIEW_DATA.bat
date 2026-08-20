@echo off
title Z.A.R.I. - View Collected Data
cd /d "%~dp0"

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& { $DocsPath = [System.Environment]::GetFolderPath('MyDocuments'); $DataDir = Join-Path $DocsPath 'ZARI_Data'; $CsvPath = Join-Path $DataDir 'context_snapshots.csv'; if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }; if (Test-Path $CsvPath) { Write-Host 'Opening CSV file and data folder...' -ForegroundColor Green; Start-Process explorer.exe -ArgumentList \"`\"$DataDir`\"\"; Start-Process notepad.exe -ArgumentList \"`\"$CsvPath`\"\" } else { Write-Host 'Opening data folder...' -ForegroundColor Yellow; Write-Host 'Data CSV is being generated. Check back in 1 minute.' -ForegroundColor Yellow; Start-Process explorer.exe -ArgumentList \"`\"$DataDir`\"\" } }"
