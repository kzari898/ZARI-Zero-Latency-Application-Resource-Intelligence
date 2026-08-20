# ==============================================================
#  uninstall_background_collector.ps1
#  Removes the ZARI background collector Scheduled Task and
#  stops any running ZariBackend process.
#  No Administrator rights required.
#
#  HOW TO RUN:
#    Right-click -> "Run with PowerShell"
# ==============================================================

$TaskName      = "ZARI_BackgroundCollector"
$StartupFolder = [System.Environment]::GetFolderPath('Startup')
$OldShortcut   = Join-Path $StartupFolder "ZARI_BackgroundCollector.lnk"

Write-Host ""
Write-Host "  Z.A.R.I. Background Collector - Uninstaller" -ForegroundColor Cyan
Write-Host "  =============================================" -ForegroundColor Cyan
Write-Host ""

# 1. Stop any running instance
$procs = Get-Process -Name "ZariBackend" -ErrorAction SilentlyContinue
if ($procs) {
    Write-Host "  Stopping running ZariBackend process(es)..." -ForegroundColor Yellow
    $procs | Stop-Process -Force
    Start-Sleep -Seconds 1
    Write-Host "  Stopped." -ForegroundColor Green
}

# 2. Remove Scheduled Task
$existingTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
if ($existingTask) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    Write-Host "  [OK] Scheduled Task removed." -ForegroundColor Green
} else {
    Write-Host "  Scheduled Task not found - nothing to remove." -ForegroundColor Yellow
}

# 3. Remove legacy startup shortcut if it exists
if (Test-Path $OldShortcut) {
    Remove-Item $OldShortcut -Force
    Write-Host "  [OK] Legacy startup shortcut removed." -ForegroundColor Green
}

Write-Host ""
Write-Host "  ZariBackend will no longer start at login." -ForegroundColor White
Write-Host "  Your collected data is preserved at:" -ForegroundColor DarkGray
$DocsPath = [System.Environment]::GetFolderPath('MyDocuments')
Write-Host "  $DocsPath\ZARI_Data\context_snapshots.csv" -ForegroundColor DarkGray
Write-Host ""
