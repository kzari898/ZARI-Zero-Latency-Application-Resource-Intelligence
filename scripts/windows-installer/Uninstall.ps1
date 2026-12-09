# Removes the background engine task/watchdog, shortcuts and program files.
# User data in Documents\ZARI_Data is kept.
$dest = $PSScriptRoot   # this script sits in the install folder, wherever the user put it

# Watchdog first, or it restarts the engine; uninstall_background_collector.ps1 leaves it behind.
Get-CimInstance Win32_Process -Filter "Name = 'wscript.exe'" | Where-Object { $_.CommandLine -like '*ZARI_Watchdog*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'ZARI_Watchdog.vbs') -ErrorAction SilentlyContinue

& "$dest\scripts\uninstall_background_collector.ps1"
Get-Process code -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dest\*" } | Stop-Process -Force
foreach ($dir in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
    Remove-Item (Join-Path $dir 'ZARI.lnk') -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 1
# This script and Uninstall.bat stay in $dest; delete that folder by hand if wanted.
Remove-Item "$dest\app", "$dest\engine", "$dest\scripts" -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n  [OK] Z.A.R.I. removed. Your data in Documents\ZARI_Data was kept.`n" -ForegroundColor Green
