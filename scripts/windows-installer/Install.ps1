# ==============================================================
#  Z.A.R.I. installer (per user, no admin).
#  Asks where to install (default %LOCALAPPDATA%\Programs\ZARI) and whether
#  to add a desktop icon, copies app + engine, registers the background
#  engine (logon task + watchdog), adds shortcuts, then shows a finish box.
# ==============================================================
$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
Add-Type -AssemblyName System.Windows.Forms
$data = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'ZARI_Data'
$owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }   # keeps the dialogs in front

# 1. Install location (Cancel keeps the default). A picked folder gets its own ZARI subfolder.
$dest = Join-Path $env:LOCALAPPDATA 'Programs\ZARI'
$pick = New-Object System.Windows.Forms.FolderBrowserDialog
$pick.Description  = "Choose where to install Z.A.R.I.  (Cancel = $dest)"
$pick.SelectedPath = Split-Path $dest
if ($pick.ShowDialog($owner) -eq 'OK' -and $pick.SelectedPath) {
    $dest = if ((Split-Path $pick.SelectedPath -Leaf) -eq 'ZARI') { $pick.SelectedPath } else { Join-Path $pick.SelectedPath 'ZARI' }
}

# 2. Desktop icon
$wantDesktop = [System.Windows.Forms.MessageBox]::Show($owner, 'Put a Z.A.R.I. icon on the desktop?', 'ZARI Setup',
    'YesNo', 'Question') -eq 'Yes'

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
# app\ holds no user data: mirror it. engine\ keeps its log/db/models, so only overwrite.
robocopy "$src\app" "$dest\app" /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copying the app failed (robocopy $LASTEXITCODE)" }
Copy-Item "$src\engine", "$src\scripts" $dest -Recurse -Force
Copy-Item "$src\Uninstall.bat", "$src\Uninstall.ps1" $dest -Force
# Lets the engine find scripts\auto_retrain_service.py for weekly retraining
Set-Content "$dest\engine\zari_repo.txt" $dest -Encoding ASCII

# Returning user: Documents\ZARI_Data survived an uninstall. No model ships with ZARI, so reuse the one
# already trained on that data; if there is none, the engine trains on the data itself a few minutes after start.
$returning = Test-Path (Join-Path $data 'zari.db')
New-Item -ItemType Directory -Force "$dest\engine\models" | Out-Null
if (Test-Path (Join-Path $data 'models\zari_forest.json')) {
    Copy-Item (Join-Path $data 'models\*') "$dest\engine\models" -Force
}

# Background engine: logon task (restarts every 3 min) + heartbeat watchdog
& "$dest\scripts\install_background_collector.ps1" -ExePath "$dest\engine\ZariBackend.exe"
if (-not (Get-ScheduledTask ZARI_BackgroundCollector -ErrorAction SilentlyContinue)) { throw "Registering the background engine failed" }

# Shortcuts: Start menu always, desktop only if chosen
$shell = New-Object -ComObject WScript.Shell
$dirs = @([Environment]::GetFolderPath('Programs'))
$desktopLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'ZARI.lnk'
if ($wantDesktop) { $dirs += [Environment]::GetFolderPath('Desktop') } else { Remove-Item $desktopLnk -ErrorAction SilentlyContinue }
foreach ($dir in $dirs) {
    $lnk = $shell.CreateShortcut((Join-Path $dir 'ZARI.lnk'))
    $lnk.TargetPath       = "$dest\app\code.exe"
    $lnk.WorkingDirectory = "$dest\app"
    $lnk.Save()
}

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Write-Host "  NOTE: Python not found. Training ZARI on this PC's data needs" -ForegroundColor Yellow
    Write-Host "  Python 3 + numpy pandas scikit-learn tensorflow." -ForegroundColor Yellow
}

Write-Host "`n  [OK] Installed to $dest" -ForegroundColor Green
Write-Host "  To remove: $dest\Uninstall.bat`n"

$learn = if ($returning) { "Your earlier ZARI data was found there, so ZARI learns from it and predicts from your own habits." }
         else { "ZARI starts with no model and predicts nothing until it has learned your habits." }
$icon  = if ($wantDesktop) { "A ZARI icon was added to your desktop and Start menu." }
         else { "No desktop icon was added (as chosen). Open ZARI from the Start menu." }
$msg = "Setup is finished.`n`nInstalled to:`n$dest`n`nYour ZARI data is stored in your Documents folder:`n$data`n`n$learn`n`n$icon"
[System.Windows.Forms.MessageBox]::Show($owner, $msg, 'ZARI Setup', 'OK', 'Information') | Out-Null
