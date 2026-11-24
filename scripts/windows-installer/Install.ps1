# ==============================================================
#  Z.A.R.I. installer (per user, no admin).
#  Copies app + engine to %LOCALAPPDATA%\Programs\ZARI, registers the
#  background engine (logon task + watchdog), adds shortcuts, starts it.
# ==============================================================
$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
$dest = Join-Path $env:LOCALAPPDATA 'Programs\ZARI'

Write-Host "`n  Installing Z.A.R.I. to $dest" -ForegroundColor Cyan

# Stop a running watchdog / engine / app from an earlier install so files can be replaced
# (watchdog first, or it restarts the engine). The app exe is code.exe: only stop the
# one inside $dest (VS Code is also Code.exe).
Get-CimInstance Win32_Process -Filter "Name = 'wscript.exe'" | Where-Object { $_.CommandLine -like '*ZARI_Watchdog*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Get-Process ZariBackend -ErrorAction SilentlyContinue | Stop-Process -Force
Get-Process code -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dest\*" } | Stop-Process -Force
Start-Sleep -Seconds 1

New-Item -ItemType Directory -Force $dest | Out-Null
# app\ holds no user data: mirror it. engine\ keeps its log/db, so only overwrite.
robocopy "$src\app" "$dest\app" /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copying the app failed (robocopy $LASTEXITCODE)" }
Copy-Item "$src\engine", "$src\scripts" $dest -Recurse -Force
Copy-Item "$src\Uninstall.bat", "$src\Uninstall.ps1" $dest -Force
# Lets the engine find scripts\auto_retrain_service.py for weekly retraining
Set-Content "$dest\engine\zari_repo.txt" $dest -Encoding ASCII

# Background engine: logon task (restarts every 3 min) + heartbeat watchdog
& "$dest\scripts\install_background_collector.ps1" -ExePath "$dest\engine\ZariBackend.exe"
if (-not (Get-ScheduledTask ZARI_BackgroundCollector -ErrorAction SilentlyContinue)) { throw "Registering the background engine failed" }

# Shortcuts
$shell = New-Object -ComObject WScript.Shell
foreach ($dir in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
    $lnk = $shell.CreateShortcut((Join-Path $dir 'ZARI.lnk'))
    $lnk.TargetPath       = "$dest\app\code.exe"
    $lnk.WorkingDirectory = "$dest\app"
    $lnk.Save()
}

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Write-Host "  NOTE: Python not found. Z.A.R.I. works with the bundled model, but weekly" -ForegroundColor Yellow
    Write-Host "  retraining on this PC's data needs Python 3 + numpy pandas scikit-learn tensorflow." -ForegroundColor Yellow
}

Write-Host "`n  [OK] Installed. Open 'ZARI' from the Desktop or Start menu." -ForegroundColor Green
Write-Host "  To remove: $dest\Uninstall.bat`n"
